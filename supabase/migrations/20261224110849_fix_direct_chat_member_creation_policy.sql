
begin;

drop policy if exists "Conversation creators or admins can add members"
  on public.conversation_members;

create policy "Conversation creators or admins can add members"
  on public.conversation_members for insert to authenticated
  with check (
    app_private.can_manage_conversation_members(conversation_id)
    or exists (
      select 1
      from public.conversations c
      where c.id = conversation_id
        and c.conversation_type = 'direct'
        and c.created_by = (select auth.uid())
        and conversation_members.user_id::text = any(
          string_to_array(substring(c.direct_key from 8), ':')
        )
    )
  );

commit;
;
