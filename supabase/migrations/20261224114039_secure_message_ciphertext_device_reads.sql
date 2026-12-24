begin;

create or replace function app_private.can_read_message_ciphertext(
  target_message_id uuid,
  target_recipient_device_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.messaging_devices recipient
    join public.messages m
      on m.id = target_message_id
    where recipient.id = target_recipient_device_id
      and recipient.user_id = (select auth.uid())
      and recipient.is_active
      and m.is_encrypted
      and m.deleted_at is null
      and app_private.can_access_conversation(m.conversation_id)
  );
$$;

revoke all on function app_private.can_read_message_ciphertext(uuid, uuid)
  from public, anon;
grant execute on function app_private.can_read_message_ciphertext(uuid, uuid)
  to authenticated;

drop policy if exists "Users can read ciphertexts addressed to their devices"
  on public.message_ciphertexts;

create policy "Users can read ciphertexts addressed to their devices"
  on public.message_ciphertexts for select to authenticated
  using (
    app_private.can_read_message_ciphertext(message_id, recipient_device_id)
  );

commit;;
