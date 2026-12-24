-- The live project had this function before the feature migration was merged.
-- On a clean database, the later 20261221090000 migration creates the function,
-- and 20261221110000 applies the SECURITY INVOKER definition after that.
do $upgrade$
begin
  if to_regprocedure('public.get_developer_rank(uuid)') is not null then
    execute $function$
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
      as $body$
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
      $body$;
    $function$;
  end if;
end
$upgrade$;
