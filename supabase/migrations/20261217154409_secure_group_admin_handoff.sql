begin;

-- Remove the broad row-update path. It overlapped with the ordinary
-- self-preferences policy and could otherwise allow a user to self-promote.
drop policy if exists "Conversation admins can manage member roles"
  on public.conversation_members;
revoke update (member_role)
  on table public.conversation_members from authenticated;

-- An authenticated admin can request a handoff only to an existing member.
-- The trigger performs the privileged role update; clients never receive
-- direct UPDATE permission on member_role.
create table if not exists public.conversation_admin_handoffs (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null
    references public.conversations(id) on delete cascade,
  from_user_id uuid not null
    references public.profiles(id) on delete cascade,
  to_user_id uuid not null
    references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint conversation_admin_handoffs_distinct_users
    check (from_user_id <> to_user_id)
);

alter table public.conversation_admin_handoffs enable row level security;
revoke all on table public.conversation_admin_handoffs from anon, authenticated;
grant insert (conversation_id, from_user_id, to_user_id)
  on table public.conversation_admin_handoffs to authenticated;

create policy "Conversation admins can request an admin handoff"
  on public.conversation_admin_handoffs for insert to authenticated
  with check (
    from_user_id = (select auth.uid())
    and public.can_manage_conversation_members(conversation_id)
    and exists (
      select 1
      from public.conversation_members cm
      where cm.conversation_id = conversation_admin_handoffs.conversation_id
        and cm.user_id = conversation_admin_handoffs.to_user_id
        and cm.user_id <> (select auth.uid())
    )
  );

create or replace function public.apply_conversation_admin_handoff()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.conversation_members
  set member_role = 'admin'
  where conversation_id = new.conversation_id
    and user_id = new.to_user_id;

  if not found then
    raise exception 'The selected developer is no longer a member of this group.'
      using errcode = 'P0002';
  end if;

  return new;
end;
$$;

revoke all on function public.apply_conversation_admin_handoff()
  from public, anon, authenticated;

drop trigger if exists conversation_admin_handoff_apply
  on public.conversation_admin_handoffs;

create trigger conversation_admin_handoff_apply
  after insert on public.conversation_admin_handoffs
  for each row execute function public.apply_conversation_admin_handoff();

commit;;
