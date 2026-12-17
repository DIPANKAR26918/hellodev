begin;

create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  conversation_type text not null,
  title text,
  direct_key text unique,
  created_by uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  last_message_at timestamptz not null default now(),
  constraint conversations_type_allowed
    check (conversation_type in ('direct', 'group')),
  constraint conversations_title_length
    check (title is null or char_length(title) between 1 and 80),
  constraint conversations_direct_key_shape
    check (
      (conversation_type = 'direct' and direct_key is not null)
      or (conversation_type = 'group' and direct_key is null)
    )
);

create index conversations_last_message_idx
  on public.conversations (last_message_at desc);

create table public.conversation_members (
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  member_role text not null default 'member',
  joined_at timestamptz not null default now(),
  last_read_at timestamptz,
  muted_until timestamptz,
  is_archived boolean not null default false,
  primary key (conversation_id, user_id),
  constraint conversation_members_role_allowed
    check (member_role in ('admin', 'member'))
);

create index conversation_members_user_idx
  on public.conversation_members (user_id, joined_at desc);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  message_type text not null default 'text',
  body text not null default '',
  media_path text,
  reply_to_message_id uuid references public.messages(id) on delete set null,
  created_at timestamptz not null default now(),
  edited_at timestamptz,
  deleted_at timestamptz,
  constraint messages_type_allowed
    check (message_type in ('text', 'image', 'video', 'file', 'system')),
  constraint messages_body_length check (char_length(body) <= 4000),
  constraint messages_payload_present
    check (
      message_type = 'system'
      or char_length(btrim(body)) > 0
      or media_path is not null
    )
);

create index messages_conversation_created_idx
  on public.messages (conversation_id, created_at desc);

create index messages_sender_created_idx
  on public.messages (sender_id, created_at desc);

create table public.message_reactions (
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  reaction text not null,
  created_at timestamptz not null default now(),
  primary key (message_id, user_id),
  constraint message_reactions_allowed
    check (reaction in ('👍', '❤️', '😂', '🔥', '🎉', '👀'))
);

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  actor_id uuid references public.profiles(id) on delete set null,
  event_type text not null,
  entity_type text not null,
  entity_id uuid,
  is_read boolean not null default false,
  created_at timestamptz not null default now(),
  constraint notifications_event_type_allowed
    check (
      event_type in (
        'follow', 'follow_request', 'like', 'comment', 'repost', 'message'
      )
    ),
  constraint notifications_entity_type_allowed
    check (
      entity_type in ('profile', 'post', 'conversation')
    )
);

create index notifications_recipient_created_idx
  on public.notifications (recipient_id, created_at desc);

create index notifications_unread_idx
  on public.notifications (recipient_id, created_at desc)
  where is_read = false;

-- These definer helpers intentionally accept no arbitrary user id: they only
-- answer membership questions for the currently authenticated account.
create or replace function public.is_conversation_member(target_conversation_id uuid)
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

create or replace function public.is_conversation_admin(target_conversation_id uuid)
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

revoke all on function public.is_conversation_member(uuid) from public, anon;
create or replace function public.can_send_to_conversation(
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
    from public.conversation_members own_member
    where own_member.conversation_id = target_conversation_id
      and own_member.user_id = (select auth.uid())
  )
  and not exists (
    select 1
    from public.conversation_members other_member
    join public.user_blocks b
      on (
        (b.blocker_id = (select auth.uid()) and b.blocked_id = other_member.user_id)
        or
        (b.blocker_id = other_member.user_id and b.blocked_id = (select auth.uid()))
      )
    where other_member.conversation_id = target_conversation_id
      and other_member.user_id <> (select auth.uid())
  );
$$;

create or replace function public.can_manage_conversation_members(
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
      and c.created_by = (select auth.uid())
  ) or public.is_conversation_admin(target_conversation_id);
$$;

revoke all on function public.is_conversation_admin(uuid) from public, anon;
revoke all on function public.can_manage_conversation_members(uuid) from public, anon;
revoke all on function public.can_send_to_conversation(uuid) from public, anon;
grant execute on function public.is_conversation_member(uuid) to authenticated;
grant execute on function public.is_conversation_admin(uuid) to authenticated;
grant execute on function public.can_manage_conversation_members(uuid) to authenticated;
grant execute on function public.can_send_to_conversation(uuid) to authenticated;

alter table public.conversations enable row level security;
revoke all on table public.conversations from anon, authenticated;
grant select, insert, update, delete on table public.conversations to authenticated;

create policy "Conversation members can read their conversations"
  on public.conversations for select to authenticated
  using (
    created_by = (select auth.uid())
    or public.is_conversation_member(id)
  );

create policy "Signed in users can create conversations"
  on public.conversations for insert to authenticated
  with check (created_by = (select auth.uid()));

create policy "Conversation admins can update group details"
  on public.conversations for update to authenticated
  using (
    created_by = (select auth.uid())
    or public.is_conversation_admin(id)
  )
  with check (
    created_by = (select auth.uid())
    or public.is_conversation_admin(id)
  );

create policy "Conversation creators can delete conversations"
  on public.conversations for delete to authenticated
  using (created_by = (select auth.uid()));

alter table public.conversation_members enable row level security;
revoke all on table public.conversation_members from anon, authenticated;
grant select, insert, delete on table public.conversation_members to authenticated;
grant update (last_read_at, muted_until, is_archived)
  on table public.conversation_members to authenticated;

create policy "Members can read their conversation membership"
  on public.conversation_members for select to authenticated
  using (public.is_conversation_member(conversation_id));

create policy "Conversation creators or admins can add members"
  on public.conversation_members for insert to authenticated
  with check (public.can_manage_conversation_members(conversation_id));

create policy "Members can update their own chat preferences"
  on public.conversation_members for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy "Members can leave and admins can remove members"
  on public.conversation_members for delete to authenticated
  using (
    user_id = (select auth.uid())
    or public.is_conversation_admin(conversation_id)
  );

alter table public.messages enable row level security;
revoke all on table public.messages from anon, authenticated;
grant select, insert, update, delete on table public.messages to authenticated;

create policy "Conversation members can read messages"
  on public.messages for select to authenticated
  using (public.is_conversation_member(conversation_id));

create policy "Conversation members can send messages as themselves"
  on public.messages for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and public.can_send_to_conversation(conversation_id)
  );

create policy "Senders can edit their own messages"
  on public.messages for update to authenticated
  using (
    sender_id = (select auth.uid())
    and public.can_send_to_conversation(conversation_id)
  )
  with check (
    sender_id = (select auth.uid())
    and public.can_send_to_conversation(conversation_id)
  );

create policy "Senders or conversation admins can delete messages"
  on public.messages for delete to authenticated
  using (
    sender_id = (select auth.uid())
    or public.is_conversation_admin(conversation_id)
  );

alter table public.message_reactions enable row level security;
revoke all on table public.message_reactions from anon, authenticated;
grant select, insert, delete on table public.message_reactions to authenticated;

create policy "Conversation members can read message reactions"
  on public.message_reactions for select to authenticated
  using (
    exists (
      select 1 from public.messages m
      where m.id = message_id
        and public.is_conversation_member(m.conversation_id)
    )
  );

create policy "Users can react as themselves"
  on public.message_reactions for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.messages m
      where m.id = message_id
        and public.is_conversation_member(m.conversation_id)
    )
  );

create policy "Users can remove their own reactions"
  on public.message_reactions for delete to authenticated
  using (user_id = (select auth.uid()));

alter table public.notifications enable row level security;
revoke all on table public.notifications from anon, authenticated;
grant select, delete on table public.notifications to authenticated;
grant update (is_read) on table public.notifications to authenticated;

create policy "Users can read their own notifications"
  on public.notifications for select to authenticated
  using (recipient_id = (select auth.uid()));

create policy "Users can mark their own notifications read"
  on public.notifications for update to authenticated
  using (recipient_id = (select auth.uid()))
  with check (recipient_id = (select auth.uid()));

create policy "Users can clear their own notifications"
  on public.notifications for delete to authenticated
  using (recipient_id = (select auth.uid()));

-- Update conversation ordering when a new message arrives.
create or replace function public.touch_conversation_last_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.conversations
    set last_message_at = new.created_at
    where id = new.conversation_id;
  return new;
end;
$$;

revoke all on function public.touch_conversation_last_message() from public, anon, authenticated;

create trigger messages_touch_conversation
  after insert on public.messages
  for each row execute function public.touch_conversation_last_message();

-- Notification writers are trigger-only; the client never writes notifications.
create or replace function public.notify_follow_event()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.notifications (
    recipient_id, actor_id, event_type, entity_type, entity_id
  )
  values (
    new.following_id,
    new.follower_id,
    case when new.status = 'pending' then 'follow_request' else 'follow' end,
    'profile',
    new.follower_id
  );
  return new;
end;
$$;

create or replace function public.notify_follow_accepted()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.status = 'pending' and new.status = 'accepted' then
    insert into public.notifications (
      recipient_id, actor_id, event_type, entity_type, entity_id
    ) values (
      new.follower_id, new.following_id, 'follow', 'profile', new.following_id
    );
  end if;
  return new;
end;
$$;

create or replace function public.notify_post_like()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_author uuid;
begin
  select p.author_id into target_author
  from public.posts p
  where p.id = new.post_id;

  if target_author is not null and target_author <> new.user_id then
    insert into public.notifications (
      recipient_id, actor_id, event_type, entity_type, entity_id
    ) values (
      target_author, new.user_id, 'like', 'post', new.post_id
    );
  end if;
  return new;
end;
$$;

create or replace function public.notify_post_comment()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_author uuid;
begin
  select p.author_id into target_author
  from public.posts p
  where p.id = new.post_id;

  if target_author is not null and target_author <> new.author_id then
    insert into public.notifications (
      recipient_id, actor_id, event_type, entity_type, entity_id
    ) values (
      target_author, new.author_id, 'comment', 'post', new.post_id
    );
  end if;
  return new;
end;
$$;

create or replace function public.notify_post_repost()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_author uuid;
begin
  select p.author_id into target_author
  from public.posts p
  where p.id = new.post_id;

  if target_author is not null and target_author <> new.user_id then
    insert into public.notifications (
      recipient_id, actor_id, event_type, entity_type, entity_id
    ) values (
      target_author, new.user_id, 'repost', 'post', new.post_id
    );
  end if;
  return new;
end;
$$;

create or replace function public.notify_new_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.notifications (
    recipient_id, actor_id, event_type, entity_type, entity_id
  )
  select
    cm.user_id,
    new.sender_id,
    'message',
    'conversation',
    new.conversation_id
  from public.conversation_members cm
  where cm.conversation_id = new.conversation_id
    and cm.user_id <> new.sender_id;
  return new;
end;
$$;

revoke all on function public.notify_follow_event() from public, anon, authenticated;
revoke all on function public.notify_follow_accepted() from public, anon, authenticated;
revoke all on function public.notify_post_like() from public, anon, authenticated;
revoke all on function public.notify_post_comment() from public, anon, authenticated;
revoke all on function public.notify_post_repost() from public, anon, authenticated;
revoke all on function public.notify_new_message() from public, anon, authenticated;

create trigger follows_notify_insert
  after insert on public.follows
  for each row execute function public.notify_follow_event();

create trigger follows_notify_accept
  after update of status on public.follows
  for each row execute function public.notify_follow_accepted();

create trigger likes_notify_insert
  after insert on public.post_likes
  for each row execute function public.notify_post_like();

create trigger comments_notify_insert
  after insert on public.post_comments
  for each row execute function public.notify_post_comment();

create trigger reposts_notify_insert
  after insert on public.post_reposts
  for each row execute function public.notify_post_repost();

create trigger messages_notify_insert
  after insert on public.messages
  for each row execute function public.notify_new_message();

-- Chat attachments stay in the private bucket and are readable only by members.
create policy "Conversation members can read chat attachments"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'hellodev-media'
    and exists (
      select 1
      from public.messages m
      where m.media_path = name
        and public.is_conversation_member(m.conversation_id)
    )
  );

-- Keep frequently changing conversation lists and chat messages live.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'conversations'
    ) then
      execute 'alter publication supabase_realtime add table public.conversations';
    end if;
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'conversation_members'
    ) then
      execute 'alter publication supabase_realtime add table public.conversation_members';
    end if;
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'messages'
    ) then
      execute 'alter publication supabase_realtime add table public.messages';
    end if;
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'notifications'
    ) then
      execute 'alter publication supabase_realtime add table public.notifications';
    end if;
  end if;
end;
$$;

commit;
