begin;

create table if not exists public.project_updates (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.builder_projects(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  update_type text not null default 'progress'
    check (update_type in ('progress', 'milestone', 'release', 'blocker')),
  title text not null check (char_length(btrim(title)) between 3 and 120),
  body text not null check (char_length(btrim(body)) between 10 and 3000),
  repository_url text,
  demo_url text,
  created_at timestamptz not null default now()
);
create index if not exists project_updates_timeline_idx
  on public.project_updates (project_id, created_at desc);

create table if not exists public.project_discussion_posts (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.builder_projects(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 2 and 2000),
  created_at timestamptz not null default now()
);
create index if not exists project_discussion_timeline_idx
  on public.project_discussion_posts (project_id, created_at desc);

create table if not exists public.project_resources (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.builder_projects(id) on delete cascade,
  added_by uuid not null references public.profiles(id) on delete cascade,
  resource_type text not null default 'other'
    check (resource_type in ('documentation', 'design', 'api', 'repository', 'demo', 'other')),
  title text not null check (char_length(btrim(title)) between 2 and 100),
  url text not null check (char_length(btrim(url)) between 8 and 2048),
  created_at timestamptz not null default now()
);
create index if not exists project_resources_project_idx
  on public.project_resources (project_id, created_at desc);

alter table public.project_updates enable row level security;
revoke all on public.project_updates from anon, authenticated;
grant select, insert, delete on public.project_updates to authenticated;

create policy "Project updates are visible to project viewers"
on public.project_updates for select to authenticated
using (
  exists (
    select 1 from public.builder_projects p
    where p.id = project_id
      and (p.visibility = 'public' or public.is_builder_project_member(p.id))
  )
);

create policy "Project members can publish build updates"
on public.project_updates for insert to authenticated
with check (
  author_id = (select auth.uid())
  and public.is_builder_project_member(project_id)
);

create policy "Authors or owners can remove project updates"
on public.project_updates for delete to authenticated
using (
  author_id = (select auth.uid())
  or public.is_builder_project_owner(project_id)
);

alter table public.project_discussion_posts enable row level security;
revoke all on public.project_discussion_posts from anon, authenticated;
grant select, insert, delete on public.project_discussion_posts to authenticated;

create policy "Project discussions are visible to project viewers"
on public.project_discussion_posts for select to authenticated
using (
  exists (
    select 1 from public.builder_projects p
    where p.id = project_id
      and (p.visibility = 'public' or public.is_builder_project_member(p.id))
  )
);

create policy "Only project members can join the team discussion"
on public.project_discussion_posts for insert to authenticated
with check (
  author_id = (select auth.uid())
  and public.is_builder_project_member(project_id)
);

create policy "Authors or owners can remove discussion posts"
on public.project_discussion_posts for delete to authenticated
using (
  author_id = (select auth.uid())
  or public.is_builder_project_owner(project_id)
);

alter table public.project_resources enable row level security;
revoke all on public.project_resources from anon, authenticated;
grant select, insert, delete on public.project_resources to authenticated;

create policy "Project resources are visible to project viewers"
on public.project_resources for select to authenticated
using (
  exists (
    select 1 from public.builder_projects p
    where p.id = project_id
      and (p.visibility = 'public' or public.is_builder_project_member(p.id))
  )
);

create policy "Project members can share resources"
on public.project_resources for insert to authenticated
with check (
  added_by = (select auth.uid())
  and public.is_builder_project_member(project_id)
);

create policy "Resource authors or owners can remove resources"
on public.project_resources for delete to authenticated
using (
  added_by = (select auth.uid())
  or public.is_builder_project_owner(project_id)
);

commit;
