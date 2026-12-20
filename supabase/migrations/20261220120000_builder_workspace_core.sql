begin;

create extension if not exists pgcrypto;

create table if not exists public.builder_projects (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 3 and 80),
  summary text not null check (char_length(btrim(summary)) between 10 and 180),
  description text not null default '' check (char_length(description) <= 5000),
  status text not null default 'in_progress'
    check (status in ('planning', 'in_progress', 'paused', 'completed')),
  visibility text not null default 'public'
    check (visibility in ('public', 'private')),
  tech_stack text[] not null default '{}'::text[],
  seeking_roles text[] not null default '{}'::text[],
  repository_url text,
  demo_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists builder_projects_discovery_idx
  on public.builder_projects (status, created_at desc) where visibility = 'public';
create index if not exists builder_projects_owner_idx
  on public.builder_projects (owner_id, created_at desc);

create table if not exists public.project_members (
  project_id uuid not null references public.builder_projects(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'contributor' check (role in ('owner', 'contributor')),
  joined_at timestamptz not null default now(),
  primary key (project_id, user_id)
);

create table if not exists public.project_join_requests (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.builder_projects(id) on delete cascade,
  requester_id uuid not null references public.profiles(id) on delete cascade,
  requested_role text not null default 'Contributor'
    check (char_length(btrim(requested_role)) between 2 and 50),
  message text not null default '' check (char_length(message) <= 1000),
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'declined', 'withdrawn')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz
);
create index if not exists project_join_requests_owner_idx
  on public.project_join_requests (project_id, status, created_at desc);

create table if not exists public.project_tasks (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.builder_projects(id) on delete cascade,
  created_by uuid not null references public.profiles(id) on delete cascade,
  assignee_id uuid references public.profiles(id) on delete set null,
  title text not null check (char_length(btrim(title)) between 3 and 120),
  description text not null default '' check (char_length(description) <= 1000),
  status text not null default 'todo'
    check (status in ('todo', 'in_progress', 'done')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists project_tasks_project_idx
  on public.project_tasks (project_id, created_at);

create table if not exists public.help_requests (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id) on delete cascade,
  request_type text not null default 'question'
    check (request_type in ('question', 'debug', 'code_review')),
  title text not null check (char_length(btrim(title)) between 8 and 120),
  description text not null check (char_length(btrim(description)) between 20 and 5000),
  tech_stack text[] not null default '{}'::text[],
  code_snippet text not null default '' check (char_length(code_snippet) <= 12000),
  repository_url text,
  status text not null default 'open'
    check (status in ('open', 'in_progress', 'resolved', 'closed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists help_requests_discovery_idx
  on public.help_requests (status, created_at desc)
  where status in ('open', 'in_progress');

create table if not exists public.help_responses (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.help_requests(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 5 and 5000),
  code_snippet text not null default '' check (char_length(code_snippet) <= 12000),
  repository_url text,
  is_accepted boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists help_responses_request_idx
  on public.help_responses (request_id, created_at);

create table if not exists public.dev_missions (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  title text not null check (char_length(btrim(title)) between 5 and 100),
  summary text not null check (char_length(btrim(summary)) between 10 and 220),
  brief text not null check (char_length(brief) <= 6000),
  difficulty text not null default 'intermediate'
    check (difficulty in ('beginner', 'intermediate', 'advanced')),
  tech_stack text[] not null default '{}'::text[],
  requirements text[] not null default '{}'::text[],
  starts_at timestamptz not null default now(),
  deadline_at timestamptz,
  is_published boolean not null default true,
  created_at timestamptz not null default now()
);
create index if not exists dev_missions_active_idx
  on public.dev_missions (is_published, deadline_at);

create table if not exists public.mission_submissions (
  id uuid primary key default gen_random_uuid(),
  mission_id uuid not null references public.dev_missions(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  description text not null check (char_length(btrim(description)) between 10 and 1500),
  repository_url text,
  demo_url text,
  review_status text not null default 'submitted'
    check (review_status in ('submitted', 'accepted', 'needs_work')),
  submitted_at timestamptz not null default now(),
  reviewed_at timestamptz,
  unique (mission_id, user_id)
);
create index if not exists mission_submissions_mission_idx
  on public.mission_submissions (mission_id, submitted_at desc);

create table if not exists public.builder_contribution_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  event_type text not null
    check (event_type in ('accepted_solution', 'project_collaboration', 'mission_submission')),
  points integer not null check (points between 1 and 100),
  source_id uuid not null,
  created_at timestamptz not null default now(),
  unique (user_id, event_type, source_id)
);
create index if not exists builder_contribution_events_user_idx
  on public.builder_contribution_events (user_id, created_at desc);

create or replace function public.is_builder_project_member(p_project_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.project_members m
    where m.project_id = p_project_id and m.user_id = (select auth.uid())
  );
$$;

create or replace function public.is_builder_project_owner(p_project_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.builder_projects p
    where p.id = p_project_id and p.owner_id = (select auth.uid())
  );
$$;

revoke all on function public.is_builder_project_member(uuid) from public, anon;
revoke all on function public.is_builder_project_owner(uuid) from public, anon;
grant execute on function public.is_builder_project_member(uuid) to authenticated;
grant execute on function public.is_builder_project_owner(uuid) to authenticated;

create or replace function public.add_builder_project_owner()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.project_members(project_id, user_id, role)
  values (new.id, new.owner_id, 'owner')
  on conflict (project_id, user_id) do nothing;
  return new;
end;
$$;
revoke all on function public.add_builder_project_owner() from public, anon, authenticated;
drop trigger if exists add_builder_project_owner on public.builder_projects;
create trigger add_builder_project_owner after insert on public.builder_projects
for each row execute function public.add_builder_project_owner();

create or replace function public.set_builder_updated_at()
returns trigger language plpgsql set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;
revoke all on function public.set_builder_updated_at() from public, anon, authenticated;
drop trigger if exists set_builder_project_updated_at on public.builder_projects;
create trigger set_builder_project_updated_at before update on public.builder_projects
for each row execute function public.set_builder_updated_at();
drop trigger if exists set_project_task_updated_at on public.project_tasks;
create trigger set_project_task_updated_at before update on public.project_tasks
for each row execute function public.set_builder_updated_at();
drop trigger if exists set_help_request_updated_at on public.help_requests;
create trigger set_help_request_updated_at before update on public.help_requests
for each row execute function public.set_builder_updated_at();

create or replace function public.validate_builder_task_membership()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.project_members m
    where m.project_id = new.project_id and m.user_id = (select auth.uid())
  ) then
    raise exception 'Only project members can manage tasks.' using errcode = '42501';
  end if;
  if new.assignee_id is not null and not exists (
    select 1 from public.project_members m
    where m.project_id = new.project_id and m.user_id = new.assignee_id
  ) then
    raise exception 'The assignee must be a project member.' using errcode = '23514';
  end if;
  return new;
end;
$$;
revoke all on function public.validate_builder_task_membership() from public, anon, authenticated;
drop trigger if exists validate_builder_task_membership on public.project_tasks;
create trigger validate_builder_task_membership before insert or update on public.project_tasks
for each row execute function public.validate_builder_task_membership();

alter table public.builder_projects enable row level security;
revoke all on public.builder_projects from anon, authenticated;
grant select, insert, update, delete on public.builder_projects to authenticated;
create policy "Visible builder projects can be read" on public.builder_projects
for select to authenticated using (
  visibility = 'public' or owner_id = (select auth.uid())
  or public.is_builder_project_member(id)
);
create policy "Developers create own builder projects" on public.builder_projects
for insert to authenticated with check (owner_id = (select auth.uid()));
create policy "Owners update builder projects" on public.builder_projects
for update to authenticated using (owner_id = (select auth.uid()))
with check (owner_id = (select auth.uid()));
create policy "Owners delete builder projects" on public.builder_projects
for delete to authenticated using (owner_id = (select auth.uid()));

alter table public.project_members enable row level security;
revoke all on public.project_members from anon, authenticated;
grant select on public.project_members to authenticated;
create policy "Project teams are visible to project viewers" on public.project_members
for select to authenticated using (
  user_id = (select auth.uid())
  or public.is_builder_project_owner(project_id)
  or exists (
    select 1 from public.builder_projects p
    where p.id = project_id and p.visibility = 'public'
  )
);

alter table public.project_join_requests enable row level security;
revoke all on public.project_join_requests from anon, authenticated;
grant select on public.project_join_requests to authenticated;
create policy "Requesters and project owners read join requests"
on public.project_join_requests for select to authenticated using (
  requester_id = (select auth.uid())
  or public.is_builder_project_owner(project_id)
);

alter table public.project_tasks enable row level security;
revoke all on public.project_tasks from anon, authenticated;
grant select, insert, update, delete on public.project_tasks to authenticated;
create policy "Project members read tasks" on public.project_tasks
for select to authenticated using (public.is_builder_project_member(project_id));
create policy "Project members create tasks" on public.project_tasks
for insert to authenticated with check (
  created_by = (select auth.uid())
  and public.is_builder_project_member(project_id)
);
create policy "Project members update tasks" on public.project_tasks
for update to authenticated using (public.is_builder_project_member(project_id))
with check (public.is_builder_project_member(project_id));
create policy "Task creators or owners delete tasks" on public.project_tasks
for delete to authenticated using (
  public.is_builder_project_member(project_id)
  and (created_by = (select auth.uid()) or public.is_builder_project_owner(project_id))
);

alter table public.help_requests enable row level security;
revoke all on public.help_requests from anon, authenticated;
grant select, insert, update, delete on public.help_requests to authenticated;
create policy "Visible help requests are readable" on public.help_requests
for select to authenticated using (
  author_id = (select auth.uid())
  or status in ('open', 'in_progress', 'resolved')
);
create policy "Developers create their help requests" on public.help_requests
for insert to authenticated with check (author_id = (select auth.uid()));
create policy "Authors update their help requests" on public.help_requests
for update to authenticated using (author_id = (select auth.uid()))
with check (author_id = (select auth.uid()));
create policy "Authors delete their help requests" on public.help_requests
for delete to authenticated using (author_id = (select auth.uid()));

alter table public.help_responses enable row level security;
revoke all on public.help_responses from anon, authenticated;
grant select, delete on public.help_responses to authenticated;
grant insert (request_id, author_id, body, code_snippet, repository_url)
on public.help_responses to authenticated;
create policy "Responses follow request visibility" on public.help_responses
for select to authenticated using (
  exists (
    select 1 from public.help_requests h
    where h.id = request_id
      and (h.author_id = (select auth.uid()) or h.status in ('open', 'in_progress', 'resolved'))
  )
);
create policy "Developers respond to active requests" on public.help_responses
for insert to authenticated with check (
  author_id = (select auth.uid())
  and exists (
    select 1 from public.help_requests h
    where h.id = request_id and h.status in ('open', 'in_progress')
  )
);
create policy "Response authors or request owners delete responses" on public.help_responses
for delete to authenticated using (
  author_id = (select auth.uid())
  or exists (
    select 1 from public.help_requests h
    where h.id = request_id and h.author_id = (select auth.uid())
  )
);

create or replace function public.accept_builder_help_response(p_response_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_request_id uuid;
  v_request_author uuid;
  v_status text;
begin
  select r.request_id, h.author_id, h.status
  into v_request_id, v_request_author, v_status
  from public.help_responses r
  join public.help_requests h on h.id = r.request_id
  where r.id = p_response_id
  for update of h;

  if v_request_id is null then
    raise exception 'Response not found.' using errcode = 'P0002';
  end if;
  if v_request_author <> (select auth.uid()) then
    raise exception 'Only the request author can accept a solution.' using errcode = '42501';
  end if;
  if v_status not in ('open', 'in_progress') then
    raise exception 'This help request is no longer active.' using errcode = '23514';
  end if;

  update public.help_responses set is_accepted = false
  where request_id = v_request_id and is_accepted;
  update public.help_responses set is_accepted = true where id = p_response_id;
  update public.help_requests set status = 'resolved' where id = v_request_id;
end;
$$;
revoke all on function public.accept_builder_help_response(uuid) from public, anon;
grant execute on function public.accept_builder_help_response(uuid) to authenticated;

alter table public.dev_missions enable row level security;
revoke all on public.dev_missions from anon, authenticated;
grant select on public.dev_missions to authenticated;
create policy "Published missions are readable" on public.dev_missions
for select to authenticated using (
  is_published and (deadline_at is null or deadline_at > now())
);

alter table public.mission_submissions enable row level security;
revoke all on public.mission_submissions from anon, authenticated;
grant select on public.mission_submissions to authenticated;
grant insert (mission_id, user_id, description, repository_url, demo_url)
on public.mission_submissions to authenticated;
grant update (description, repository_url, demo_url)
on public.mission_submissions to authenticated;
create policy "Submissions visible to the community" on public.mission_submissions
for select to authenticated using (
  user_id = (select auth.uid())
  or exists (
    select 1 from public.dev_missions m
    where m.id = mission_id and m.is_published
  )
);
create policy "Developers submit active missions once" on public.mission_submissions
for insert to authenticated with check (
  user_id = (select auth.uid())
  and exists (
    select 1 from public.dev_missions m
    where m.id = mission_id and m.is_published
      and (m.deadline_at is null or m.deadline_at > now())
  )
);
create policy "Authors edit submitted missions" on public.mission_submissions
for update to authenticated using (
  user_id = (select auth.uid()) and review_status = 'submitted'
) with check (
  user_id = (select auth.uid()) and review_status = 'submitted'
);

alter table public.builder_contribution_events enable row level security;
revoke all on public.builder_contribution_events from anon, authenticated;
grant select on public.builder_contribution_events to authenticated;
create policy "Developers read their own contribution ledger"
on public.builder_contribution_events for select to authenticated
using (user_id = (select auth.uid()));

create or replace function public.record_builder_contribution()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if tg_table_name = 'project_members' then
    if new.role = 'contributor' then
      insert into public.builder_contribution_events(user_id, event_type, points, source_id)
      values (new.user_id, 'project_collaboration', 10, new.project_id)
      on conflict (user_id, event_type, source_id) do nothing;
    end if;
  elsif tg_table_name = 'help_responses' then
    if new.is_accepted and (
      tg_op = 'INSERT' or not coalesce(old.is_accepted, false)
    ) then
      insert into public.builder_contribution_events(user_id, event_type, points, source_id)
      values (new.author_id, 'accepted_solution', 25, new.id)
      on conflict (user_id, event_type, source_id) do nothing;
    end if;
  elsif tg_table_name = 'mission_submissions' then
    insert into public.builder_contribution_events(user_id, event_type, points, source_id)
    values (new.user_id, 'mission_submission', 5, new.id)
    on conflict (user_id, event_type, source_id) do nothing;
  end if;
  return new;
end;
$$;
revoke all on function public.record_builder_contribution() from public, anon, authenticated;
create trigger record_project_collaboration after insert on public.project_members
for each row execute function public.record_builder_contribution();
create trigger record_accepted_help_solution after insert or update of is_accepted
on public.help_responses for each row execute function public.record_builder_contribution();
create trigger record_mission_submission after insert on public.mission_submissions
for each row execute function public.record_builder_contribution();

create or replace function public.get_builder_reputation(p_user_id uuid default null)
returns table(points integer, accepted_solutions integer, projects_joined integer, missions_submitted integer)
language sql stable security definer set search_path = ''
as $$
  select
    coalesce(sum(e.points), 0)::integer,
    count(*) filter (where e.event_type = 'accepted_solution')::integer,
    count(*) filter (where e.event_type = 'project_collaboration')::integer,
    count(*) filter (where e.event_type = 'mission_submission')::integer
  from public.builder_contribution_events e
  where e.user_id = coalesce(p_user_id, (select auth.uid()))
    and (
      e.user_id = (select auth.uid())
      or exists (
        select 1 from public.profiles p
        where p.id = coalesce(p_user_id, (select auth.uid()))
          and p.is_private = false
      )
    );
$$;
revoke all on function public.get_builder_reputation(uuid) from public, anon;
grant execute on function public.get_builder_reputation(uuid) to authenticated;

create or replace function public.get_builder_leaderboard(p_limit integer default 10)
returns table(
  user_id uuid, username text, display_name text, avatar_url text,
  points integer, accepted_solutions integer, projects_joined integer, missions_submitted integer
)
language sql stable security definer set search_path = ''
as $$
  select
    p.id, p.username, p.display_name, p.avatar_url,
    coalesce(sum(e.points), 0)::integer,
    count(*) filter (where e.event_type = 'accepted_solution')::integer,
    count(*) filter (where e.event_type = 'project_collaboration')::integer,
    count(*) filter (where e.event_type = 'mission_submission')::integer
  from public.profiles p
  left join public.builder_contribution_events e on e.user_id = p.id
  where p.is_private = false
  group by p.id, p.username, p.display_name, p.avatar_url
  having coalesce(sum(e.points), 0) > 0
  order by coalesce(sum(e.points), 0) desc, p.username asc
  limit greatest(1, least(coalesce(p_limit, 10), 20));
$$;
revoke all on function public.get_builder_leaderboard(integer) from public, anon;
grant execute on function public.get_builder_leaderboard(integer) to authenticated;

insert into public.dev_missions(
  slug, title, summary, brief, difficulty, tech_stack, requirements,
  starts_at, deadline_at, is_published
) values (
  'weather-workbench-v1',
  'Build a Weather Workbench',
  'Create a polished weather experience with real-time data and a useful forecast.',
  'Build a weather application that helps someone decide what to do next. Use a public weather API, handle loading and error states, and make current conditions easy to scan. Explain the decisions behind the interface, not just the screenshots.',
  'intermediate',
  array['Flutter', 'React', 'API integration', 'UI engineering']::text[],
  array[
    'Show current conditions and temperature.',
    'Display a multi-day forecast.',
    'Handle location denial and API failures gracefully.',
    'Include loading, empty and retry states.',
    'Share a repository and a short demo.'
  ]::text[],
  now(), now() + interval '14 days', true
) on conflict (slug) do nothing;

commit;
