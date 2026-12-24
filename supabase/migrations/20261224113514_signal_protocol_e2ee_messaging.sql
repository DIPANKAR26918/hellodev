begin;

alter table public.messages
  add column if not exists is_encrypted boolean not null default false;

alter table public.messages
  drop constraint if exists messages_type_allowed;
alter table public.messages
  add constraint messages_type_allowed
  check (
    message_type = any (
      array['text','image','video','file','system','encrypted']::text[]
    )
  );

alter table public.messages
  drop constraint if exists messages_payload_present;
alter table public.messages
  add constraint messages_payload_present
  check (
    message_type = 'system'
    or is_encrypted
    or char_length(btrim(body)) > 0
    or media_path is not null
  );

alter table public.messages
  add constraint messages_encryption_type_consistent
  check (is_encrypted = (message_type = 'encrypted'));

create table public.messaging_devices (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  installation_id text not null,
  protocol_device_id smallint not null check (protocol_device_id between 1 and 127),
  registration_id integer not null check (registration_id between 1 and 16383),
  identity_public_key text not null,
  signed_pre_key_id integer not null check (signed_pre_key_id > 0),
  signed_pre_key_public text not null,
  signed_pre_key_signature text not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  unique (user_id, installation_id),
  unique (user_id, protocol_device_id)
);

create index messaging_devices_user_active_idx
  on public.messaging_devices(user_id, is_active)
  where is_active;

create table public.messaging_one_time_prekeys (
  device_id uuid not null references public.messaging_devices(id) on delete cascade,
  key_id integer not null check (key_id > 0),
  public_key text not null,
  claimed_at timestamptz,
  created_at timestamptz not null default now(),
  primary key (device_id, key_id)
);

create index messaging_one_time_prekeys_available_idx
  on public.messaging_one_time_prekeys(device_id, created_at)
  where claimed_at is null;

create table public.messaging_kyber_prekeys (
  device_id uuid not null references public.messaging_devices(id) on delete cascade,
  key_id integer not null check (key_id > 0),
  public_key text not null,
  signature text not null,
  claimed_at timestamptz,
  created_at timestamptz not null default now(),
  primary key (device_id, key_id)
);

create index messaging_kyber_prekeys_available_idx
  on public.messaging_kyber_prekeys(device_id, created_at)
  where claimed_at is null;

create table public.message_ciphertexts (
  message_id uuid not null references public.messages(id) on delete cascade,
  sender_device_id uuid not null references public.messaging_devices(id) on delete cascade,
  recipient_device_id uuid not null references public.messaging_devices(id) on delete cascade,
  message_type smallint not null check (message_type in (2, 3)),
  ciphertext text not null check (char_length(ciphertext) between 1 and 500000),
  created_at timestamptz not null default now(),
  primary key (message_id, recipient_device_id),
  check (sender_device_id <> recipient_device_id)
);

create index message_ciphertexts_recipient_created_idx
  on public.message_ciphertexts(recipient_device_id, created_at desc);

alter table public.messaging_devices enable row level security;
alter table public.messaging_one_time_prekeys enable row level security;
alter table public.messaging_kyber_prekeys enable row level security;
alter table public.message_ciphertexts enable row level security;

revoke all on public.messaging_devices from anon, authenticated;
revoke all on public.messaging_one_time_prekeys from anon, authenticated;
revoke all on public.messaging_kyber_prekeys from anon, authenticated;
revoke all on public.message_ciphertexts from anon, authenticated;
grant select on public.message_ciphertexts to authenticated;

create policy "Users can read ciphertexts addressed to their devices"
  on public.message_ciphertexts for select to authenticated
  using (
    exists (
      select 1
      from public.messaging_devices recipient
      join public.messages m on m.id = message_id
      where recipient.id = recipient_device_id
        and recipient.user_id = (select auth.uid())
        and recipient.is_active
        and m.is_encrypted
        and app_private.can_access_conversation(m.conversation_id)
    )
  );

create or replace function public.register_messaging_device(
  p_installation_id text,
  p_registration_id integer,
  p_identity_public_key text,
  p_signed_pre_key_id integer,
  p_signed_pre_key_public text,
  p_signed_pre_key_signature text,
  p_one_time_pre_keys jsonb default '[]'::jsonb,
  p_kyber_pre_keys jsonb default '[]'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_device_id uuid;
  v_protocol_device_id integer;
  v_existing_identity text;
  v_max_protocol_id integer;
  v_key jsonb;
begin
  if v_actor is null then
    raise exception 'Sign in to register an encrypted messaging device.'
      using errcode = '28000';
  end if;
  if p_installation_id is null
     or char_length(p_installation_id) < 16
     or char_length(p_installation_id) > 128
     or p_registration_id is null
     or p_registration_id < 1
     or p_registration_id > 16383
     or char_length(coalesce(p_identity_public_key, '')) < 40
     or p_signed_pre_key_id is null
     or p_signed_pre_key_id < 1
     or char_length(coalesce(p_signed_pre_key_public, '')) < 40
     or char_length(coalesce(p_signed_pre_key_signature, '')) < 40 then
    raise exception 'The supplied device key bundle is invalid.';
  end if;
  if jsonb_typeof(coalesce(p_one_time_pre_keys, '[]'::jsonb)) <> 'array'
     or jsonb_array_length(coalesce(p_one_time_pre_keys, '[]'::jsonb)) > 100
     or jsonb_typeof(coalesce(p_kyber_pre_keys, '[]'::jsonb)) <> 'array'
     or jsonb_array_length(coalesce(p_kyber_pre_keys, '[]'::jsonb)) > 100 then
    raise exception 'The pre-key batch is invalid.';
  end if;

  -- Serialize device-ID allocation for one account.
  perform 1 from public.profiles p
  where p.id = v_actor
  for update;
  if not found then
    raise exception 'Complete your developer profile before registering this device.';
  end if;

  select d.id, d.protocol_device_id, d.identity_public_key
    into v_device_id, v_protocol_device_id, v_existing_identity
  from public.messaging_devices d
  where d.user_id = v_actor
    and d.installation_id = p_installation_id
  for update;

  if v_device_id is not null then
    if v_existing_identity <> p_identity_public_key then
      raise exception 'This installation has a different identity key. Start a new secure installation instead of replacing it.';
    end if;

    update public.messaging_devices
    set registration_id = p_registration_id,
        signed_pre_key_id = p_signed_pre_key_id,
        signed_pre_key_public = p_signed_pre_key_public,
        signed_pre_key_signature = p_signed_pre_key_signature,
        is_active = true,
        last_seen_at = now()
    where id = v_device_id;
  else
    select coalesce(max(d.protocol_device_id), 0)
      into v_max_protocol_id
    from public.messaging_devices d
    where d.user_id = v_actor;
    v_protocol_device_id := v_max_protocol_id + 1;
    if v_protocol_device_id > 127 then
      raise exception 'This account has reached the Signal device limit.';
    end if;

    insert into public.messaging_devices (
      user_id, installation_id, protocol_device_id, registration_id,
      identity_public_key, signed_pre_key_id, signed_pre_key_public,
      signed_pre_key_signature
    )
    values (
      v_actor, p_installation_id, v_protocol_device_id, p_registration_id,
      p_identity_public_key, p_signed_pre_key_id, p_signed_pre_key_public,
      p_signed_pre_key_signature
    )
    returning id into v_device_id;
  end if;

  for v_key in
    select value from jsonb_array_elements(coalesce(p_one_time_pre_keys, '[]'::jsonb))
  loop
    if coalesce((v_key->>'key_id')::integer, 0) <= 0
       or char_length(coalesce(v_key->>'public_key', '')) < 40 then
      raise exception 'A one-time pre-key is malformed.';
    end if;
    insert into public.messaging_one_time_prekeys(device_id, key_id, public_key)
    values (v_device_id, (v_key->>'key_id')::integer, v_key->>'public_key')
    on conflict (device_id, key_id) do nothing;
  end loop;

  for v_key in
    select value from jsonb_array_elements(coalesce(p_kyber_pre_keys, '[]'::jsonb))
  loop
    if coalesce((v_key->>'key_id')::integer, 0) <= 0
       or char_length(coalesce(v_key->>'public_key', '')) < 40
       or char_length(coalesce(v_key->>'signature', '')) < 40 then
      raise exception 'A post-quantum pre-key is malformed.';
    end if;
    insert into public.messaging_kyber_prekeys(
      device_id, key_id, public_key, signature
    )
    values (
      v_device_id, (v_key->>'key_id')::integer,
      v_key->>'public_key', v_key->>'signature'
    )
    on conflict (device_id, key_id) do nothing;
  end loop;

  return jsonb_build_object(
    'device_id', v_device_id,
    'protocol_device_id', v_protocol_device_id
  );
end;
$$;

revoke all on function public.register_messaging_device(
  text, integer, text, integer, text, text, jsonb, jsonb
) from public, anon;
grant execute on function public.register_messaging_device(
  text, integer, text, integer, text, text, jsonb, jsonb
) to authenticated;

create or replace function public.get_conversation_messaging_devices(
  p_conversation_id uuid
)
returns table (
  device_id uuid,
  user_id uuid,
  protocol_device_id integer
)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null
     or not app_private.can_access_conversation(p_conversation_id) then
    raise exception 'Conversation is not available.';
  end if;

  return query
  select d.id, d.user_id, d.protocol_device_id::integer
  from public.messaging_devices d
  join public.conversation_members cm
    on cm.user_id = d.user_id
   and cm.conversation_id = p_conversation_id
  where d.is_active
  order by d.user_id, d.protocol_device_id;
end;
$$;

revoke all on function public.get_conversation_messaging_devices(uuid)
  from public, anon;
grant execute on function public.get_conversation_messaging_devices(uuid)
  to authenticated;

create or replace function public.claim_messaging_prekey_bundle(
  p_conversation_id uuid,
  p_device_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_device public.messaging_devices%rowtype;
  v_one_time_id integer;
  v_one_time_public text;
  v_kyber_id integer;
  v_kyber_public text;
  v_kyber_signature text;
begin
  if v_actor is null
     or not app_private.can_access_conversation(p_conversation_id) then
    raise exception 'Conversation is not available.';
  end if;

  select d.* into v_device
  from public.messaging_devices d
  join public.conversation_members cm
    on cm.user_id = d.user_id
   and cm.conversation_id = p_conversation_id
  where d.id = p_device_id
    and d.is_active
  for update of d;

  if not found then
    raise exception 'The target device is not part of this conversation.';
  end if;

  select p.key_id, p.public_key
    into v_one_time_id, v_one_time_public
  from public.messaging_one_time_prekeys p
  where p.device_id = p_device_id
    and p.claimed_at is null
  order by p.created_at, p.key_id
  for update skip locked
  limit 1;

  if found then
    update public.messaging_one_time_prekeys
    set claimed_at = now()
    where device_id = p_device_id
      and key_id = v_one_time_id;
  end if;

  select p.key_id, p.public_key, p.signature
    into v_kyber_id, v_kyber_public, v_kyber_signature
  from public.messaging_kyber_prekeys p
  where p.device_id = p_device_id
    and p.claimed_at is null
  order by p.created_at, p.key_id
  for update skip locked
  limit 1;

  if not found then
    raise exception 'The target device has no unused post-quantum pre-keys. Ask its owner to open HelloDev and refresh secure keys.';
  end if;

  update public.messaging_kyber_prekeys
  set claimed_at = now()
  where device_id = p_device_id
    and key_id = v_kyber_id;

  return jsonb_build_object(
    'device_id', v_device.id,
    'user_id', v_device.user_id,
    'protocol_device_id', v_device.protocol_device_id,
    'registration_id', v_device.registration_id,
    'identity_public_key', v_device.identity_public_key,
    'signed_pre_key_id', v_device.signed_pre_key_id,
    'signed_pre_key_public', v_device.signed_pre_key_public,
    'signed_pre_key_signature', v_device.signed_pre_key_signature,
    'one_time_pre_key_id', v_one_time_id,
    'one_time_pre_key_public', v_one_time_public,
    'kyber_pre_key_id', v_kyber_id,
    'kyber_pre_key_public', v_kyber_public,
    'kyber_pre_key_signature', v_kyber_signature
  );
end;
$$;

revoke all on function public.claim_messaging_prekey_bundle(uuid, uuid)
  from public, anon;
grant execute on function public.claim_messaging_prekey_bundle(uuid, uuid)
  to authenticated;

create or replace function public.create_encrypted_message(
  p_conversation_id uuid,
  p_sender_device_id uuid,
  p_recipient_envelopes jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_sender public.messaging_devices%rowtype;
  v_message_id uuid;
  v_expected_count integer;
  v_received_count integer;
  v_distinct_count integer;
begin
  if v_actor is null
     or not app_private.can_send_to_conversation(p_conversation_id) then
    raise exception 'Conversation is not available for sending.';
  end if;

  select d.* into v_sender
  from public.messaging_devices d
  where d.id = p_sender_device_id
    and d.user_id = v_actor
    and d.is_active
  for update;

  if not found then
    raise exception 'Register this installation for encrypted messaging first.';
  end if;

  if jsonb_typeof(p_recipient_envelopes) <> 'array'
     or jsonb_array_length(p_recipient_envelopes) = 0
     or jsonb_array_length(p_recipient_envelopes) > 128 then
    raise exception 'The encrypted message has an invalid recipient list.';
  end if;

  select count(*)::integer
    into v_expected_count
  from public.messaging_devices d
  join public.conversation_members cm
    on cm.user_id = d.user_id
   and cm.conversation_id = p_conversation_id
  where d.is_active
    and d.id <> p_sender_device_id;

  select count(*)::integer,
         count(distinct (item->>'recipient_device_id'))::integer
    into v_received_count, v_distinct_count
  from jsonb_array_elements(p_recipient_envelopes) as envelopes(item);

  if v_received_count <> v_expected_count
     or v_received_count <> v_distinct_count then
    raise exception 'The encrypted envelopes do not cover every active conversation device.';
  end if;

  if exists (
    select 1
    from public.messaging_devices d
    join public.conversation_members cm
      on cm.user_id = d.user_id
     and cm.conversation_id = p_conversation_id
    where d.is_active
      and d.id <> p_sender_device_id
      and not exists (
        select 1
        from jsonb_array_elements(p_recipient_envelopes) as envelopes(item)
        where (item->>'recipient_device_id')::uuid = d.id
      )
  ) or exists (
    select 1
    from jsonb_array_elements(p_recipient_envelopes) as envelopes(item)
    where not exists (
      select 1
      from public.messaging_devices d
      join public.conversation_members cm
        on cm.user_id = d.user_id
       and cm.conversation_id = p_conversation_id
      where d.id = (item->>'recipient_device_id')::uuid
        and d.is_active
        and d.id <> p_sender_device_id
    )
  ) then
    raise exception 'An encrypted envelope targets an invalid conversation device.';
  end if;

  if exists (
    select 1
    from jsonb_array_elements(p_recipient_envelopes) as envelopes(item)
    where coalesce((item->>'message_type')::integer, 0) not in (2, 3)
       or char_length(coalesce(item->>'ciphertext', '')) = 0
  ) then
    raise exception 'An encrypted envelope is malformed.';
  end if;

  insert into public.messages (
    conversation_id, sender_id, message_type, body, media_path, is_encrypted
  )
  values (
    p_conversation_id, v_actor, 'encrypted', '', null, true
  )
  returning id into v_message_id;

  insert into public.message_ciphertexts (
    message_id, sender_device_id, recipient_device_id, message_type, ciphertext
  )
  select
    v_message_id,
    p_sender_device_id,
    (item->>'recipient_device_id')::uuid,
    (item->>'message_type')::smallint,
    item->>'ciphertext'
  from jsonb_array_elements(p_recipient_envelopes) as envelopes(item);

  return v_message_id;
end;
$$;

revoke all on function public.create_encrypted_message(uuid, uuid, jsonb)
  from public, anon;
grant execute on function public.create_encrypted_message(uuid, uuid, jsonb)
  to authenticated;

-- New app clients may only create messages through the encrypted RPC.
-- Existing historical rows remain readable but are not retroactively encrypted.
revoke insert on table public.messages from authenticated;

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'message_ciphertexts'
    ) then
      execute 'alter publication supabase_realtime add table public.message_ciphertexts';
    end if;
  end if;
end;
$$;

commit;;
