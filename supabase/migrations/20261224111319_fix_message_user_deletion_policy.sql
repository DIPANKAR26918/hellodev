begin;

create or replace function app_private.can_hide_message(
  target_message_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.messages m
    where m.id = target_message_id
      and app_private.can_access_conversation(m.conversation_id)
  );
$$;

revoke all on function app_private.can_hide_message(uuid) from public, anon;
grant execute on function app_private.can_hide_message(uuid) to authenticated;

drop policy if exists "Users can hide messages in conversations they can access"
  on public.message_user_deletions;

create policy "Users can hide messages in conversations they can access"
  on public.message_user_deletions for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and app_private.can_hide_message(message_id)
  );

commit;;
