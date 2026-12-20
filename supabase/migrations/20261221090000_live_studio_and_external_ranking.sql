begin;

-- Live Studio: organize discovery by topic and let hosts attach a real VS Code
-- Live Share invitation. Media calls are launched through the configured
-- meeting provider; this schema never pretends the shared text editor is video.
alter table public.developer_sessions
  add column if not exists topic text not null default 'General',
  add column if not exists vscode_live_share_url text;

alter table public.developer_sessions
  drop constraint if exists developer_sessions_topic_check;
alter table public.developer_sessions
  add constraint developer_sessions_topic_check
  check (topic in (
    'General', 'Web development', 'Mobile development', 'AI / ML',
    'Data structures', 'Open source', 'Backend', 'DevOps', 'UI / UX'
  ));

alter table public.developer_sessions
  drop constraint if exists developer_sessions_vscode_live_share_url_check;
alter table public.developer_sessions
  add constraint developer_sessions_vscode_live_share_url_check
  check (
    vscode_live_share_url is null
    or vscode_live_share_url ~* '^https://[^[:space:]]+$'
  );

grant update (vscode_live_share_url) on public.developer_sessions to authenticated;

-- External developer identities. Handles are user-managed; the score snapshots
-- are written only by the authenticated Supabase Edge Function using service role.
create table if not exists public.developer_platform_accounts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  platform text not null
    check (platform in ('leetcode', 'codeforces', 'stackoverflow')),
  handle text not null check (char_length(btrim(handle)) between 1 and 100),
  profile_url text not null check (profile_url ~* '^https://'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, platform)
);

create unique index if not exists developer_platform_accounts_handle_idx
  on public.developer_platform_accounts(platform, lower(handle));

create table if not exists public.developer_platform_stats (
  account_id uuid primary key references public.developer_platform_accounts(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  platform text not null
    check (platform in ('leetcode', 'codeforces', 'stackoverflow')),
  accepted_problems integer not null default 0 check (accepted_problems >= 0),
  easy_solved integer not null default 0 check (easy_solved >= 0),
  medium_solved integer not null default 0 check (medium_solved >= 0),
  hard_solved integer not null default 0 check (hard_solved >= 0),
  rating integer not null default 0,
  max_rating integer not null default 0,
  reputation integer not null default 0,
  answer_count integer not null default 0 check (answer_count >= 0),
  question_count integer not null default 0 check (question_count >= 0),
  contest_count integer not null default 0 check (contest_count >= 0),
  active_days integer not null default 0 check (active_days >= 0),
  platform_rank bigint,
  platform_points integer not null default 0 check (platform_points >= 0),
  last_synced_at timestamptz not null default now(),
  sync_error text,
  raw_stats jsonb not null default '{}'::jsonb
);

create index if not exists developer_platform_stats_user_idx
  on public.developer_platform_stats(user_id, platform);

alter table public.developer_platform_accounts enable row level security;
alter table public.developer_platform_stats enable row level security;

revoke all on public.developer_platform_accounts from anon, authenticated;
grant select, insert, update, delete on public.developer_platform_accounts to authenticated;

create policy "Developers read their own or visible platform accounts"
  on public.developer_platform_accounts for select to authenticated
  using (
    user_id = (select auth.uid())
    or exists (
      select 1 from public.profiles p
      where p.id = user_id and p.is_private = false
    )
  );

create policy "Developers manage their own platform accounts"
  on public.developer_platform_accounts for insert to authenticated
  with check (user_id = (select auth.uid()));

create policy "Developers update their own platform accounts"
  on public.developer_platform_accounts for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy "Developers remove their own platform accounts"
  on public.developer_platform_accounts for delete to authenticated
  using (user_id = (select auth.uid()));

revoke all on public.developer_platform_stats from anon, authenticated;
grant select on public.developer_platform_stats to authenticated;

create policy "Platform statistics follow profile visibility"
  on public.developer_platform_stats for select to authenticated
  using (
    user_id = (select auth.uid())
    or exists (
      select 1 from public.profiles p
      where p.id = user_id and p.is_private = false
    )
  );

-- A single scorecard powers the profile and ranking surfaces. External points
-- complement, rather than replace, reputation earned by contributing in HelloDev.
create or replace function public.get_developer_rank(p_user_id uuid default null)
returns table (
  app_points integer,
  platform_points integer,
  total_points integer,
  accepted_solutions integer,
  questions_asked integer,
  solutions_shared integer,
  projects_joined integer,
  missions_submitted integer,
  posts_published integer,
  live_sessions_hosted integer
)
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  target_user_id uuid := coalesce(p_user_id, (select auth.uid()));
begin
  if target_user_id is null then
    return;
  end if;

  if target_user_id <> (select auth.uid()) and not exists (
    select 1 from public.profiles p
    where p.id = target_user_id and p.is_private = false
  ) then
    return;
  end if;

  return query
  with contribution as (
    select
      coalesce(sum(e.points), 0)::integer as points,
      count(*) filter (where e.event_type = 'accepted_solution')::integer as accepted_solutions,
      count(*) filter (where e.event_type = 'project_collaboration')::integer as projects_joined,
      count(*) filter (where e.event_type = 'mission_submission')::integer as missions_submitted
    from public.builder_contribution_events e
    where e.user_id = target_user_id
  ),
  platform as (
    select coalesce(sum(s.platform_points), 0)::integer as points
    from public.developer_platform_stats s
    where s.user_id = target_user_id
  )
  select
    contribution.points,
    platform.points,
    (contribution.points + platform.points)::integer,
    contribution.accepted_solutions,
    (select count(*)::integer from public.help_requests h where h.author_id = target_user_id),
    (select count(*)::integer from public.help_responses r where r.author_id = target_user_id),
    contribution.projects_joined,
    contribution.missions_submitted,
    (select count(*)::integer from public.posts p where p.author_id = target_user_id),
    (select count(*)::integer from public.developer_sessions s where s.host_id = target_user_id)
  from contribution cross join platform;
end;
$function$;

revoke all on function public.get_developer_rank(uuid) from public, anon;
grant execute on function public.get_developer_rank(uuid) to authenticated;

-- Keep the existing leaderboard contract for callers, but rank by combined
-- HelloDev contributions and public external-platform performance.
create or replace function public.get_builder_leaderboard(p_limit integer default 10)
returns table(
  user_id uuid,
  username text,
  display_name text,
  avatar_url text,
  points integer,
  accepted_solutions integer,
  projects_joined integer,
  missions_submitted integer
)
language sql
stable
security definer
set search_path = ''
as $function$
  select
    p.id,
    p.username,
    p.display_name,
    p.avatar_url,
    (coalesce(contribution.points, 0) + coalesce(platform.points, 0))::integer as points,
    coalesce(contribution.accepted_solutions, 0)::integer,
    coalesce(contribution.projects_joined, 0)::integer,
    coalesce(contribution.missions_submitted, 0)::integer
  from public.profiles p
  left join lateral (
    select
      sum(e.points)::integer as points,
      count(*) filter (where e.event_type = 'accepted_solution')::integer as accepted_solutions,
      count(*) filter (where e.event_type = 'project_collaboration')::integer as projects_joined,
      count(*) filter (where e.event_type = 'mission_submission')::integer as missions_submitted
    from public.builder_contribution_events e
    where e.user_id = p.id
  ) contribution on true
  left join lateral (
    select sum(s.platform_points)::integer as points
    from public.developer_platform_stats s
    where s.user_id = p.id
  ) platform on true
  where p.is_private = false
    and coalesce(contribution.points, 0) + coalesce(platform.points, 0) > 0
  order by
    coalesce(contribution.points, 0) + coalesce(platform.points, 0) desc,
    p.username asc
  limit greatest(1, least(coalesce(p_limit, 10), 20));
$function$;

revoke all on function public.get_builder_leaderboard(integer) from public, anon;
grant execute on function public.get_builder_leaderboard(integer) to authenticated;

-- Supabase Data API table grants are explicit; keep the service-only sync
-- writes working while authenticated users remain restricted by RLS.
grant select, insert, update, delete
  on public.developer_platform_accounts to service_role;
grant select, insert, update, delete
  on public.developer_platform_stats to service_role;

commit;
