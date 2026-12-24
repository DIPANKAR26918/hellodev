begin;

-- Allow an existing conversation admin (or the original creator) to transfer
-- admin status safely when leaving or when promoting another trusted member.
grant update (member_role) on table public.conversation_members to authenticated;

create policy "Conversation admins can manage member roles"
  on public.conversation_members for update to authenticated
  using (public.can_manage_conversation_members(conversation_id))
  with check (public.can_manage_conversation_members(conversation_id));

commit;;
