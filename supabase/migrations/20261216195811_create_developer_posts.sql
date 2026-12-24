begin;

create table public.posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles (id) on delete cascade,
  post_type text not null,
  title text,
  body text not null,
  repository_url text,
  project_url text,
  tech_stack text[] not null default '{}'::text[],
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint posts_type_allowed
    check (post_type in (
      'build_log',
      'project_showcase',
      'technical_discussion',
      'collaboration_request'
    )),
  constraint posts_title_length
    check (title is null or char_length(btrim(title)) between 1 and 120),
  constraint posts_body_length
    check (char_length(btrim(body)) between 1 and 3000),
  constraint posts_repository_url_http
    check (
      repository_url is null
      or left(lower(repository_url), 8) = 'https://'
      or left(lower(repository_url), 7) = 'http://'
    ),
  constraint posts_project_url_http
    check (
      project_url is null
      or left(lower(project_url), 8) = 'https://'
      or left(lower(project_url), 7) = 'http://'
    ),
  constraint posts_tech_stack_limit
    check (cardinality(tech_stack) <= 8)
);

create index posts_feed_created_at_idx
  on public.posts (created_at desc);

create index posts_author_created_at_idx
  on public.posts (author_id, created_at desc);

revoke all on table public.posts from anon, authenticated;
grant select on table public.posts to anon, authenticated;
grant insert, update, delete on table public.posts to authenticated;

alter table public.posts enable row level security;

create policy "Published posts are publicly readable"
  on public.posts
  for select
  to anon, authenticated
  using (true);

create policy "Users can create their own posts"
  on public.posts
  for insert
  to authenticated
  with check (
    (select auth.uid()) is not null
    and (select auth.uid()) = author_id
  );

create policy "Users can update their own posts"
  on public.posts
  for update
  to authenticated
  using (
    (select auth.uid()) is not null
    and (select auth.uid()) = author_id
  )
  with check (
    (select auth.uid()) is not null
    and (select auth.uid()) = author_id
  );

create policy "Users can delete their own posts"
  on public.posts
  for delete
  to authenticated
  using (
    (select auth.uid()) is not null
    and (select auth.uid()) = author_id
  );

create trigger set_posts_updated_at
  before update on public.posts
  for each row execute function public.set_profile_updated_at();

commit;;
