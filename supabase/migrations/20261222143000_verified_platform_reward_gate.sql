begin;

-- Public handles and public API snapshots are not proof of account ownership.
-- Only a trusted server-side provider verification flow may set this flag.
alter table public.developer_platform_accounts
  add column if not exists ownership_verified boolean not null default false,
  add column if not exists ownership_verified_at timestamptz;

-- Keep ordinary clients from setting ownership_verified. Profile linking remains
-- possible, but the verification columns are service-role-only.
revoke insert, update on public.developer_platform_accounts
  from anon, authenticated;
grant insert (user_id, platform, handle, profile_url)
  on public.developer_platform_accounts to authenticated;
grant update (handle, profile_url, updated_at)
  on public.developer_platform_accounts to authenticated;

-- Re-linking a different handle must revoke any earlier ownership proof.
create or replace function public.reset_developer_platform_verification_on_identity_change()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $function$
begin
  if new.handle is distinct from old.handle
     or new.platform is distinct from old.platform then
    new.ownership_verified := false;
    new.ownership_verified_at := null;
  end if;
  return new;
end;
$function$;

drop trigger if exists reset_developer_platform_verification_on_identity_change
  on public.developer_platform_accounts;
create trigger reset_developer_platform_verification_on_identity_change
before update of handle, platform on public.developer_platform_accounts
for each row
execute function public.reset_developer_platform_verification_on_identity_change();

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
security invoker
set search_path = ''
as $function$
declare
  target_user_id uuid := coalesce(p_user_id, (select auth.uid()));
begin
  if target_user_id is null or target_user_id <> (select auth.uid()) then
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
    join public.developer_platform_accounts a
      on a.id = s.account_id
     and a.ownership_verified = true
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
    join public.developer_platform_accounts a
      on a.id = s.account_id
     and a.ownership_verified = true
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

commit;
