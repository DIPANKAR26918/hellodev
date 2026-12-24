begin;

-- A receipt row exists for every recipient of a message. The sender is
-- deliberately excluded; read/delivery state is therefore recipient-only.
create table if not exists public.message_receipts (
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  delivered_at timestamptz,
  read_at timestamptz,
  primary key (message_id, user_id),
  constraint message_receipts_read_requires_delivery
    check (read_at is null or delivered_at is not null)
);

create index if not exists message_receipts_user_read_idx
  on public.message_receipts (user_id, read_at, message_id);

alter table public.message_receipts enable row level security;
revoke all on table public.message_receipts from anon, authenticated;
grant select, update (delivered_at, read_at)
  on table public.message_receipts to authenticated;

create policy "Conversation members can read message receipts"
  on public.message_receipts for select to authenticated
  using (
    exists (
      select 1
      from public.messages m
      where m.id = message_id
        and public.is_conversation_member(m.conversation_id)
    )
  );

create policy "Recipients can update their own message receipts"
  on public.message_receipts for update to authenticated
  using (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.messages m
      where m.id = message_id
        and m.sender_id <> (select auth.uid())
        and public.is_conversation_member(m.conversation_id)
    )
  )
  with check (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.messages m
      where m.id = message_id
        and m.sender_id <> (select auth.uid())
        and public.is_conversation_member(m.conversation_id)
    )
  );

create or replace function public.create_message_receipts()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.message_receipts (message_id, user_id)
  select new.id, cm.user_id
  from public.conversation_members cm
  where cm.conversation_id = new.conversation_id
    and cm.user_id <> new.sender_id
  on conflict (message_id, user_id) do nothing;

  return new;
end;
$$;

revoke all on function public.create_message_receipts() from public, anon, authenticated;

create trigger messages_create_receipts
  after insert on public.messages
  for each row execute function public.create_message_receipts();

-- Backfill receipts for messages that existed before this migration.
insert into public.message_receipts (message_id, user_id)
select m.id, cm.user_id
from public.messages m
join public.conversation_members cm
  on cm.conversation_id = m.conversation_id
where cm.user_id <> m.sender_id
on conflict (message_id, user_id) do nothing;

-- A message reaction table already exists; add the lookup index used by inbox
-- hydration and subscribe to the table for live updates.
create index if not exists message_reactions_user_idx
  on public.message_reactions (user_id, created_at desc);

-- Keep message notifications respectful of mute and archive preferences.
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
    and cm.user_id <> new.sender_id
    and cm.is_archived = false
    and (cm.muted_until is null or cm.muted_until <= now());

  return new;
end;
$$;

revoke all on function public.notify_new_message() from public, anon, authenticated;

-- Keep untrusted clients from flooding every conversation. The advisory lock
-- serializes concurrent sends from the same account before the count is read.
create or replace function public.enforce_message_rate_limit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  recent_count integer;
begin
  perform pg_advisory_xact_lock(hashtextextended(new.sender_id::text, 0));

  select count(*)::integer
    into recent_count
  from public.messages m
  where m.sender_id = new.sender_id
    and m.created_at > now() - interval '10 seconds';

  if recent_count >= 12 then
    raise exception 'You are sending messages too quickly. Please wait a moment.'
      using errcode = 'P0001';
  end if;

  return new;
end;
$$;

revoke all on function public.enforce_message_rate_limit() from public, anon, authenticated;

create trigger messages_enforce_rate_limit
  before insert on public.messages
  for each row execute function public.enforce_message_rate_limit();

-- Allow members to report abusive chat messages through the existing,
-- insert-only report workflow.
alter table public.content_reports
  drop constraint if exists content_reports_target_allowed;

alter table public.content_reports
  add constraint content_reports_target_allowed
  check (target_type in ('post', 'profile', 'comment', 'story', 'message'));

-- Supporting indexes for the FK lookups identified by Supabase's advisor.
create index if not exists content_reports_reporter_idx
  on public.content_reports (reporter_id);
create index if not exists conversations_created_by_idx
  on public.conversations (created_by);
create index if not exists messages_reply_to_idx
  on public.messages (reply_to_message_id)
  where reply_to_message_id is not null;
create index if not exists notifications_actor_idx
  on public.notifications (actor_id)
  where actor_id is not null;
create index if not exists post_comments_parent_idx
  on public.post_comments (parent_id)
  where parent_id is not null;
create index if not exists user_blocks_blocked_idx
  on public.user_blocks (blocked_id);
 
-- The new realtime tables are safe to add only if the publication exists and
-- does not already contain them.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'message_receipts'
    ) then
      execute 'alter publication supabase_realtime add table public.message_receipts';
    end if;
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'message_reactions'
    ) then
      execute 'alter publication supabase_realtime add table public.message_reactions';
    end if;
  end if;
end;
$$;

commit;
