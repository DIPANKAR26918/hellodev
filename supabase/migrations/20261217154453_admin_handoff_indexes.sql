begin;

create index if not exists conversation_admin_handoffs_conversation_idx
  on public.conversation_admin_handoffs (conversation_id);
create index if not exists conversation_admin_handoffs_from_user_idx
  on public.conversation_admin_handoffs (from_user_id);
create index if not exists conversation_admin_handoffs_to_user_idx
  on public.conversation_admin_handoffs (to_user_id);

commit;;
