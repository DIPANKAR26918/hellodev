begin;

-- A declined request should not permanently prevent a developer from trying again.
alter table public.project_join_requests
  drop constraint if exists project_join_requests_project_id_requester_id_key;

create unique index if not exists project_join_requests_one_pending_idx
  on public.project_join_requests (project_id, requester_id)
  where status = 'pending';

create or replace function public.request_to_join_builder_project(
  p_project_id uuid,
  p_requested_role text,
  p_message text default ''
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_owner_id uuid;
  v_visibility text;
  v_existing_status text;
begin
  select owner_id, visibility
  into v_owner_id, v_visibility
  from public.builder_projects
  where id = p_project_id;

  if v_owner_id is null then
    raise exception 'Project not found.' using errcode = 'P0002';
  end if;
  if v_owner_id = (select auth.uid()) then
    raise exception 'You already own this project.' using errcode = '23514';
  end if;
  if v_visibility <> 'public' then
    raise exception 'This project is not accepting public requests.'
      using errcode = '42501';
  end if;
  if exists (
    select 1 from public.project_members
    where project_id = p_project_id and user_id = (select auth.uid())
  ) then
    raise exception 'You are already a member of this project.'
      using errcode = '23514';
  end if;

  select status into v_existing_status
  from public.project_join_requests
  where project_id = p_project_id
    and requester_id = (select auth.uid());

  if v_existing_status = 'pending' then
    raise exception 'Your request is already awaiting review.'
      using errcode = '23505';
  end if;

  insert into public.project_join_requests (
    project_id, requester_id, requested_role, message, status, reviewed_at
  )
  values (
    p_project_id,
    (select auth.uid()),
    left(coalesce(nullif(btrim(p_requested_role), ''), 'Contributor'), 50),
    left(coalesce(p_message, ''), 1000),
    'pending',
    null
  )
  on conflict (project_id, requester_id)
  where status = 'pending'
  do nothing;
end;
$$;

revoke all on function public.request_to_join_builder_project(uuid, text, text)
  from public, anon;
grant execute on function public.request_to_join_builder_project(uuid, text, text)
  to authenticated;

commit;
