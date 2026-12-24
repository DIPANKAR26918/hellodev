begin;

-- Private typing channels: only authenticated members of the matching
-- conversation may join/receive presence or publish their own typing state.
-- RLS is already enabled and managed by Supabase on realtime.messages.
drop policy if exists "Conversation members can receive chat typing presence"
  on realtime.messages;
create policy "Conversation members can receive chat typing presence"
  on realtime.messages for select to authenticated
  using (
    extension = 'presence'
    and case
      when realtime.topic() ~
        '^chat-typing-[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
      then exists (
        select 1
        from public.conversation_members cm
        where cm.conversation_id = substring(realtime.topic() from 13)::uuid
          and cm.user_id = (select auth.uid())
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
      then exists (
        select 1
        from public.conversation_members cm
        where cm.conversation_id = substring(realtime.topic() from 13)::uuid
          and cm.user_id = (select auth.uid())
      )
      else false
    end
  );

commit;;
