begin;

-- The creator must be able to read the just-inserted conversation row during
-- INSERT ... RETURNING. Message and membership access remain membership-gated.
drop policy if exists "Conversation members can read their conversations"
  on public.conversations;

create policy "Conversation members can read their conversations"
  on public.conversations for select to authenticated
  using (
    created_by = (select auth.uid())
    or app_private.can_access_conversation(id)
  );

commit;;
