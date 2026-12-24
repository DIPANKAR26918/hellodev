create or replace function public.search_public_developers(
  p_query text default null,
  p_skills text[] default '{}'::text[],
  p_roles text[] default '{}'::text[],
  p_availability text default 'any',
  p_verified_only boolean default false,
  p_limit integer default 50
)
returns table (
  id uuid,
  username text,
  display_name text,
  bio text,
  avatar_url text,
  tech_stack text[],
  collaboration_roles text[],
  availability_status text,
  is_verified boolean
)
language sql
stable
set search_path = ''
as $$
  select
    p.id,
    p.username,
    p.display_name,
    p.bio,
    p.avatar_url,
    p.tech_stack,
    p.collaboration_roles,
    p.availability_status,
    exists (
      select 1 from public.verified_developer_badges v where v.user_id = p.id
    ) as is_verified
  from public.profiles p
  where p.is_private = false
    and p.moderation_hidden_at is null
    and p.id <> (select auth.uid())
    and (
      coalesce(btrim(p_query), '') = ''
      or p.id::text = btrim(p_query)
      or concat_ws(
        ' ',
        p.username,
        p.display_name,
        p.bio,
        array_to_string(p.tech_stack, ' '),
        array_to_string(p.collaboration_roles, ' ')
      ) ilike '%' || btrim(p_query) || '%'
    )
    and (
      coalesce(cardinality(p_skills), 0) = 0
      or exists (
        select 1
        from unnest(p.tech_stack) as profile_skill(value)
        join unnest(p_skills) as requested_skill(value)
          on lower(btrim(profile_skill.value)) = lower(btrim(requested_skill.value))
      )
    )
    and (
      coalesce(cardinality(p_roles), 0) = 0
      or exists (
        select 1
        from unnest(p.collaboration_roles) as profile_role(value)
        join unnest(p_roles) as requested_role(value)
          on lower(btrim(profile_role.value)) = lower(btrim(requested_role.value))
      )
    )
    and (
      coalesce(p_availability, 'any') = 'any'
      or p.availability_status = p_availability
    )
    and (
      not coalesce(p_verified_only, false)
      or exists (
        select 1 from public.verified_developer_badges v where v.user_id = p.id
      )
    )
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = (select auth.uid()) and b.blocked_id = p.id)
         or (b.blocker_id = p.id and b.blocked_id = (select auth.uid()))
    )
  order by p.username asc
  limit greatest(1, least(coalesce(p_limit, 50), 100));
$$;