begin;

drop function if exists public.create_encrypted_message(uuid, uuid, jsonb);

create or replace function public.create_encrypted_message(
  p_conversation_id uuid,
  p_sender_device_id uuid,
  p_recipient_envelopes jsonb,
  p_media_path text default null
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

  if p_media_path is not null and (
    char_length(p_media_path) > 512
    or split_part(p_media_path, '/', 1) <> v_actor::text
    or split_part(p_media_path, '/', 2) <> 'chat'
    or split_part(p_media_path, '/', 3) <> p_conversation_id::text
    or split_part(p_media_path, '/', 4) not like 'e2ee-%'
    or split_part(p_media_path, '/', 5) <> ''
  ) then
    raise exception 'Encrypted attachment path is invalid.';
  end if;

  if exists (
    select 1
    from public.conversation_members cm
    where cm.conversation_id = p_conversation_id
      and not exists (
        select 1
        from public.messaging_devices d
        where d.user_id = cm.user_id
          and d.is_active
      )
  ) then
    raise exception 'Every conversation member needs an active encrypted messaging device before secure messages can be sent.';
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
       or char_length(item->>'ciphertext') > 500000
  ) then
    raise exception 'An encrypted envelope is malformed.';
  end if;

  insert into public.messages (
    conversation_id,
    sender_id,
    message_type,
    body,
    media_path,
    is_encrypted
  )
  values (
    p_conversation_id,
    v_actor,
    'encrypted',
    '',
    p_media_path,
    true
  )
  returning id into v_message_id;

  insert into public.message_ciphertexts (
    message_id,
    sender_device_id,
    sender_user_id,
    sender_protocol_device_id,
    recipient_device_id,
    message_type,
    ciphertext
  )
  select
    v_message_id,
    p_sender_device_id,
    v_sender.user_id,
    v_sender.protocol_device_id,
    (item->>'recipient_device_id')::uuid,
    (item->>'message_type')::smallint,
    item->>'ciphertext'
  from jsonb_array_elements(p_recipient_envelopes) as envelopes(item);

  return v_message_id;
end;
$$;

revoke all on function public.create_encrypted_message(uuid, uuid, jsonb, text)
  from public, anon;
grant execute on function public.create_encrypted_message(uuid, uuid, jsonb, text)
  to authenticated;

commit;