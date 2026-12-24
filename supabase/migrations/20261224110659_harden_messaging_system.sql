
begin;

-- Move chat authorization helpers behind an unexposed schema. Public wrappers
-- remain SECURITY INVOKER so the client cannot invoke a privileged helper
-- with an arbitrary user id.
create or replace function app_private.is_conversation_member(
  target_conversation_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.conversation_members cm
    where cm.conversation_id = target_conversation_id
      and cm.user_id = (select auth.uid())
  );
$$;

create or replace function app_private.is_conversation_admin(
  target_conversation_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.conversation_members cm
    where cm.conversation_id = target_conversation_id
      and cm.user_id = (select auth.uid())
      and cm.member_role = 'admin'
  );
$$;

create or replace function app_private.can_access_conversation(
  target_conversation_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.conversations c
    join public.conversation_members own_member
      on own_member.conversation_id = c.id
     and own_member.user_id = (select auth.uid())
    where c.id = target_conversation_id
      and (
        c.conversation_type = 'group'
        or not exists (
          select 1
          from public.conversation_members other_member
          join public.user_blocks b
            on (
              (b.blocker_id = (select auth.uid())
               and b.blocked_id = other_member.user_id)
              or
              (b.blocker_id = other_member.user_id
               and b.blocked_id = (select auth.uid()))
            )
          where other_member.conversation_id = c.id
            and other_member.user_id <> (select auth.uid())
        )
      )
  );
$$;

create or replace function app_private.can_send_to_conversation(
  target_conversation_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select app_private.can_access_conversation(target_conversation_id);
$$;

create or replace function app_private.can_manage_conversation_members(
  target_conversation_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.conversations c
    where c.id = target_conversation_id
      and c.conversation_type = 'group'
      and (
        c.created_by = (select auth.uid())
        or app_private.is_conversation_admin(c.id)
      )
  );
$$;

grant usage on schema app_private to authenticated;
revoke all on function app_private.is_conversation_member(uuid) from public, anon;
revoke all on function app_private.is_conversation_admin(uuid) from public, anon;
revoke all on function app_private.can_access_conversation(uuid) from public, anon;
revoke all on function app_private.can_send_to_conversation(uuid) from public, anon;
revoke all on function app_private.can_manage_conversation_members(uuid) from public, anon;
grant execute on function app_private.is_conversation_member(uuid) to authenticated;
grant execute on function app_private.is_conversation_admin(uuid) to authenticated;
grant execute on function app_private.can_access_conversation(uuid) to authenticated;
grant execute on function app_private.can_send_to_conversation(uuid) to authenticated;
grant execute on function app_private.can_manage_conversation_members(uuid) to authenticated;

create or replace function public.is_conversation_member(
  target_conversation_id uuid
)
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$ select app_private.is_conversation_member(target_conversation_id); $$;

create or replace function public.is_conversation_admin(
  target_conversation_id uuid
)
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$ select app_private.is_conversation_admin(target_conversation_id); $$;

create or replace function public.can_send_to_conversation(
  target_conversation_id uuid
)
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$ select app_private.can_send_to_conversation(target_conversation_id); $$;

create or replace function public.can_manage_conversation_members(
  target_conversation_id uuid
)
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$ select app_private.can_manage_conversation_members(target_conversation_id); $$;

revoke all on function public.is_conversation_member(uuid) from public, anon;
revoke all on function public.is_conversation_admin(uuid) from public, anon;
revoke all on function public.can_send_to_conversation(uuid) from public, anon;
revoke all on function public.can_manage_conversation_members(uuid) from public, anon;
grant execute on function public.is_conversation_member(uuid) to authenticated;
grant execute on function public.is_conversation_admin(uuid) to authenticated;
grant execute on function public.can_send_to_conversation(uuid) to authenticated;
grant execute on function public.can_manage_conversation_members(uuid) to authenticated;

-- One transaction creates the conversation and every membership row. Direct
-- chats use the existing canonical direct_key, so concurrent starts converge
-- on the same row instead of creating duplicate or half-created conversations.
create or replace function public.create_conversation(
  p_participant_ids uuid[],
  p_title text default null
)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_members uuid[];
  v_profile_count integer;
  v_conversation_id uuid;
  v_direct_key text;
  v_other_user uuid;
begin
  if v_actor is null then
    raise exception 'Sign in before starting a conversation.'
      using errcode = '28000';
  end if;

  select array_agg(d.user_id order by d.user_id)
    into v_members
  from (
    select distinct candidate as user_id
    from unnest(coalesce(p_participant_ids, '{}'::uuid[]) || array[v_actor])
      as candidates(candidate)
    where candidate is not null
  ) d;

  if coalesce(cardinality(v_members), 0) < 2 then
    raise exception 'Choose at least one other developer.';
  end if;

  if cardinality(v_members) > 50 then
    raise exception 'A conversation can have at most 50 members.';
  end if;

  select count(*)::integer
    into v_profile_count
  from public.profiles p
  where p.id = any(v_members);

  if v_profile_count <> cardinality(v_members) then
    raise exception 'One or more selected developers are unavailable.';
  end if;

  if cardinality(v_members) = 2 then
    select member_id
      into v_other_user
    from unnest(v_members) as members(member_id)
    where member_id <> v_actor
    limit 1;

    if exists (
      select 1
      from public.user_blocks b
      where (b.blocker_id = v_actor and b.blocked_id = v_other_user)
         or (b.blocker_id = v_other_user and b.blocked_id = v_actor)
    ) then
      raise exception 'This developer is unavailable for direct messages.';
    end if;

    v_direct_key := 'direct:' || array_to_string(v_members, ':');

    insert into public.conversations (
      conversation_type, direct_key, created_by
    )
    values ('direct', v_direct_key, v_actor)
    on conflict (direct_key) do nothing
    returning id into v_conversation_id;

    if v_conversation_id is null then
      select c.id
        into v_conversation_id
      from public.conversations c
      where c.direct_key = v_direct_key;

      if v_conversation_id is null then
        raise exception 'The existing direct conversation is not accessible.';
      end if;

      if exists (
        select 1
        from unnest(v_members) selected(user_id)
        where not exists (
          select 1
          from public.conversation_members cm
          where cm.conversation_id = v_conversation_id
            and cm.user_id = selected.user_id
        )
      ) then
        raise exception 'The existing direct conversation is incomplete.';
      end if;
    else
      insert into public.conversation_members (
        conversation_id, user_id, member_role
      )
      select
        v_conversation_id,
        member_id,
        case when member_id = v_actor then 'admin' else 'member' end
      from unnest(v_members) as members(member_id);
    end if;
  else
    if nullif(btrim(coalesce(p_title, '')), '') is null
       or char_length(btrim(p_title)) > 80 then
      raise exception 'Give your group a name of 1–80 characters.';
    end if;

    insert into public.conversations (
      conversation_type, title, created_by
    )
    values ('group', btrim(p_title), v_actor)
    returning id into v_conversation_id;

    insert into public.conversation_members (
      conversation_id, user_id, member_role
    )
    select
      v_conversation_id,
      member_id,
      case when member_id = v_actor then 'admin' else 'member' end
    from unnest(v_members) as members(member_id);
  end if;

  return v_conversation_id;
end;
$$;

revoke all on function public.create_conversation(uuid[], text) from public, anon;
grant execute on function public.create_conversation(uuid[], text) to authenticated;

-- Keep groups and direct chats within their intended membership limits. New
-- members start with a current read cursor instead of inheriting old unread
-- messages from before they joined.
create or replace function app_private.enforce_conversation_member_limits()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_type text;
  v_count integer;
begin
  select c.conversation_type
    into v_type
  from public.conversations c
  where c.id = new.conversation_id
  for update;

  if v_type is null then
    raise exception 'Conversation not found.';
  end if;

  select count(*)::integer
    into v_count
  from public.conversation_members cm
  where cm.conversation_id = new.conversation_id;

  if v_type = 'direct' and v_count >= 2 then
    raise exception 'A direct conversation can only have two members.';
  end if;

  if v_type = 'group' and v_count >= 50 then
    raise exception 'A group can have at most 50 members.';
  end if;

  new.last_read_at := coalesce(new.last_read_at, now());
  return new;
end;
$$;

revoke all on function app_private.enforce_conversation_member_limits() from public, anon, authenticated;
drop trigger if exists conversation_member_limits on public.conversation_members;
create trigger conversation_member_limits
  before insert on public.conversation_members
  for each row execute function app_private.enforce_conversation_member_limits();

-- A per-user hide is distinct from deleting a message for every participant.
create table if not exists public.message_user_deletions (
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  deleted_at timestamptz not null default now(),
  primary key (message_id, user_id)
);

create index if not exists message_user_deletions_user_idx
  on public.message_user_deletions (user_id, deleted_at desc);

alter table public.message_user_deletions enable row level security;
revoke all on table public.message_user_deletions from anon, authenticated;
grant select, insert on table public.message_user_deletions to authenticated;

drop policy if exists "Users can read their own message deletions"
  on public.message_user_deletions;
create policy "Users can read their own message deletions"
  on public.message_user_deletions for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists "Users can hide messages in conversations they can access"
  on public.message_user_deletions;
create policy "Users can hide messages in conversations they can access"
  on public.message_user_deletions for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (
      select 1
      from public.messages m
      where m.id = message_id
        and app_private.can_access_conversation(m.conversation_id)
    )
  );

-- Direct updates to message content and receipt timestamps are removed. The
-- narrowly-scoped RPCs below perform sender deletion and read acknowledgement.
drop policy if exists "Senders can edit their own messages" on public.messages;
drop policy if exists "Senders or conversation admins can delete messages" on public.messages;
revoke update, delete on table public.messages from authenticated;

drop policy if exists "Recipients can update their own message receipts"
  on public.message_receipts;
revoke update on table public.message_receipts from authenticated;

revoke update (last_read_at) on table public.conversation_members from authenticated;

create or replace function app_private.mark_conversation_read(
  p_conversation_id uuid,
  p_message_ids uuid[]
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_now timestamptz := now();
begin
  if v_actor is null then
    raise exception 'Sign in to mark messages as read.'
      using errcode = '28000';
  end if;

  if not app_private.can_access_conversation(p_conversation_id) then
    raise exception 'Conversation is not available.';
  end if;

  update public.message_receipts mr
  set delivered_at = coalesce(mr.delivered_at, v_now),
      read_at = coalesce(mr.read_at, v_now)
  from public.messages m
  where mr.message_id = m.id
    and mr.user_id = v_actor
    and m.conversation_id = p_conversation_id
    and m.sender_id <> v_actor
    and mr.read_at is null
    and (
      coalesce(cardinality(p_message_ids), 0) = 0
      or m.id = any(p_message_ids)
    );

  update public.conversation_members cm
  set last_read_at = greatest(
    coalesce(cm.last_read_at, '-infinity'::timestamptz),
    v_now
  )
  where cm.conversation_id = p_conversation_id
    and cm.user_id = v_actor;
end;
$$;

revoke all on function app_private.mark_conversation_read(uuid, uuid[]) from public, anon;
grant execute on function app_private.mark_conversation_read(uuid, uuid[]) to authenticated;

create or replace function public.mark_conversation_read(
  p_conversation_id uuid,
  p_message_ids uuid[] default '{}'::uuid[]
)
returns void
language sql
security invoker
set search_path = ''
as $$
  select app_private.mark_conversation_read(p_conversation_id, p_message_ids);
$$;

revoke all on function public.mark_conversation_read(uuid, uuid[]) from public, anon;
grant execute on function public.mark_conversation_read(uuid, uuid[]) to authenticated;

create or replace function app_private.delete_message_for_everyone(
  p_message_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
begin
  if v_actor is null then
    raise exception 'Sign in before deleting a message.'
      using errcode = '28000';
  end if;

  update public.messages m
  set body = 'Message deleted',
      media_path = null,
      deleted_at = now()
  where m.id = p_message_id
    and m.sender_id = v_actor
    and m.deleted_at is null
    and app_private.can_access_conversation(m.conversation_id);

  return found;
end;
$$;

revoke all on function app_private.delete_message_for_everyone(uuid) from public, anon;
grant execute on function app_private.delete_message_for_everyone(uuid) to authenticated;

create or replace function public.delete_message_for_everyone(
  p_message_id uuid
)
returns boolean
language sql
security invoker
set search_path = ''
as $$
  select app_private.delete_message_for_everyone(p_message_id);
$$;

revoke all on function public.delete_message_for_everyone(uuid) from public, anon;
grant execute on function public.delete_message_for_everyone(uuid) to authenticated;

-- Blocked users cannot open existing direct-message history or send new DMs.
-- Blocking does not break shared group conversations.
drop policy if exists "Conversation members can read their conversations"
  on public.conversations;
create policy "Conversation members can read their conversations"
  on public.conversations for select to authenticated
  using (app_private.can_access_conversation(id));

drop policy if exists "Conversation admins can update group details"
  on public.conversations;
create policy "Conversation admins can update group details"
  on public.conversations for update to authenticated
  using (
    app_private.can_access_conversation(id)
    and conversation_type = 'group'
    and (
      created_by = (select auth.uid())
      or app_private.is_conversation_admin(id)
    )
  )
  with check (
    app_private.can_access_conversation(id)
    and conversation_type = 'group'
    and (
      created_by = (select auth.uid())
      or app_private.is_conversation_admin(id)
    )
  );

drop policy if exists "Conversation creators can delete conversations"
  on public.conversations;
revoke delete on table public.conversations from authenticated;

drop policy if exists "Members can read their conversation membership"
  on public.conversation_members;
create policy "Members can read their conversation membership"
  on public.conversation_members for select to authenticated
  using (app_private.can_access_conversation(conversation_id));

drop policy if exists "Conversation creators or admins can add members"
  on public.conversation_members;
create policy "Conversation creators or admins can add members"
  on public.conversation_members for insert to authenticated
  with check (app_private.can_manage_conversation_members(conversation_id));

drop policy if exists "Conversation members can read messages" on public.messages;
create policy "Conversation members can read messages"
  on public.messages for select to authenticated
  using (
    app_private.can_access_conversation(conversation_id)
    and moderation_hidden_at is null
    and not exists (
      select 1
      from public.message_user_deletions d
      where d.message_id = messages.id
        and d.user_id = (select auth.uid())
    )
  );

drop policy if exists "Conversation members can read message receipts"
  on public.message_receipts;
create policy "Conversation members can read message receipts"
  on public.message_receipts for select to authenticated
  using (
    exists (
      select 1
      from public.messages m
      where m.id = message_id
        and app_private.can_access_conversation(m.conversation_id)
    )
  );

drop policy if exists "Conversation members can read message reactions"
  on public.message_reactions;
create policy "Conversation members can read message reactions"
  on public.message_reactions for select to authenticated
  using (
    exists (
      select 1
      from public.messages m
      where m.id = message_id
        and app_private.can_access_conversation(m.conversation_id)
        and m.deleted_at is null
    )
  );

drop policy if exists "Users can react as themselves" on public.message_reactions;
create policy "Users can react as themselves"
  on public.message_reactions for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (
      select 1
      from public.messages m
      where m.id = message_id
        and app_private.can_access_conversation(m.conversation_id)
        and m.deleted_at is null
    )
  );

drop policy if exists "Users can remove their own reactions" on public.message_reactions;
create policy "Users can remove their own reactions"
  on public.message_reactions for delete to authenticated
  using (
    user_id = (select auth.uid())
    and exists (
      select 1
      from public.messages m
      where m.id = message_id
        and app_private.can_access_conversation(m.conversation_id)
    )
  );

drop policy if exists "Conversation members can read chat attachments"
  on storage.objects;
create policy "Conversation members can read chat attachments"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'hellodev-media'
    and exists (
      select 1
      from public.messages m
      where m.media_path = name
        and m.deleted_at is null
        and app_private.can_access_conversation(m.conversation_id)
    )
  );

-- Realtime presence for a blocked direct conversation is no longer authorized.
drop policy if exists "Conversation members can receive chat typing presence"
  on realtime.messages;
create policy "Conversation members can receive chat typing presence"
  on realtime.messages for select to authenticated
  using (
    extension = 'presence'
    and case
      when realtime.topic() ~
        '^chat-typing-[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
      then app_private.can_access_conversation(
        substring(realtime.topic() from 13)::uuid
      )
      else false
    end
  );

drop policy if exists "Conversation members can publish chat typing presence"
  on realtime.messages;
create policy "Conversation members can publish chat typing presence"
  on realtime.messages for insert to authenticated
  with check (
    extension = 'presence'
    and case
      when realtime.topic() ~
        '^chat-typing-[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
      then app_private.can_access_conversation(
        substring(realtime.topic() from 13)::uuid
      )
      else false
    end
  );

-- Keep inboxes reactive when either participant blocks the other, and when a
-- user hides a message for themselves.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'message_user_deletions'
    ) then
      execute 'alter publication supabase_realtime add table public.message_user_deletions';
    end if;
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'user_blocks'
    ) then
      execute 'alter publication supabase_realtime add table public.user_blocks';
    end if;
  end if;
end;
$$;

commit;
;
