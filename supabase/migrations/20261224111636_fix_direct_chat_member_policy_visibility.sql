begin;

create or replace function app_private.can_add_direct_chat_member(
  target_conversation_id uuid,
  target_user_id uuid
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
      and c.conversation_type = 'direct'
      and c.created_by = (select auth.uid())
      and target_user_id::text = any(
        string_to_array(substring(c.direct_key from 8), ':')
      )
  );
$$;

revoke all on function app_private.can_add_direct_chat_member(uuid, uuid)
  from public, anon;
grant execute on function app_private.can_add_direct_chat_member(uuid, uuid)
  to authenticated;

drop policy if exists "Conversation creators or admins can add members"
  on public.conversation_members;

create policy "Conversation creators or admins can add members"
  on public.conversation_members for insert to authenticated
  with check (
    app_private.can_manage_conversation_members(conversation_id)
    or app_private.can_add_direct_chat_member(conversation_id, user_id)
  );

commit;;
