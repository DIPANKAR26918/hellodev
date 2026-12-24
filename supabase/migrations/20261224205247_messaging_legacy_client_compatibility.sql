begin;

-- Legacy app versions do not register Signal devices and send plaintext rows
-- directly. Permit that path only while at least one conversation member has
-- no active Signal device. The helper lives in the non-exposed app_private
-- schema and returns no details about conversations the caller cannot access.
create or replace function app_private.conversation_has_unregistered_messaging_device(
  target_conversation_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select app_private.can_access_conversation(target_conversation_id)
     and exists (
       select 1
       from public.conversation_members cm
       where cm.conversation_id = target_conversation_id
         and not exists (
           select 1
           from public.messaging_devices d
           where d.user_id = cm.user_id
             and d.is_active
         )
     );
$$;

revoke all on function app_private.conversation_has_unregistered_messaging_device(uuid)
  from public, anon;
grant execute on function app_private.conversation_has_unregistered_messaging_device(uuid)
  to authenticated;

-- Older clients still insert ordinary text/media message rows. Keep that
-- backwards-compatible path tightly gated: all members must not yet have
-- active Signal devices, and encrypted/system rows can never use this policy.
drop policy if exists "Conversation members can send messages as themselves"
  on public.messages;

create policy "Conversation members can send compatibility plaintext messages"
  on public.messages
  for insert
  to authenticated
  with check (
    sender_id = (select auth.uid())
    and not is_encrypted
    and message_type in ('text', 'image', 'video', 'file')
    and app_private.can_send_to_conversation(conversation_id)
    and not app_private.is_current_user_restricted('messaging'::text)
    and app_private.conversation_has_unregistered_messaging_device(conversation_id)
  );

grant insert on table public.messages to authenticated;

commit;
