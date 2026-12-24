create or replace function public.search_nearby_developers(
  p_radius_km integer default 50,
  p_limit integer default 12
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
  is_verified boolean,
  distance_km integer
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_lat double precision;
  v_lon double precision;
  v_radius integer := greatest(1, least(coalesce(p_radius_km, 50), 100));
begin
  if v_actor is null then
    raise exception 'Sign in to search nearby developers.';
  end if;

  select own.latitude, own.longitude
    into v_lat, v_lon
  from public.developer_location_presence own
  where own.user_id = v_actor
    and own.is_discoverable
    and own.expires_at > now();

  if v_lat is null or v_lon is null then
    return;
  end if;

  return query
  with candidates as (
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
        select 1 from public.verified_developer_badges badge
        where badge.user_id = p.id
      ) as is_verified,
      (round(
        (6371.0 * acos(
          greatest(-1.0, least(1.0,
            sin(radians(v_lat)) * sin(radians(location.latitude))
            + cos(radians(v_lat)) * cos(radians(location.latitude))
            * cos(radians(location.longitude - v_lon))
          ))
        )) / 5.0
      ) * 5)::integer as distance_km
    from public.developer_location_presence location
    join public.profiles p on p.id = location.user_id
    where p.id <> v_actor
      and p.is_private = false
      and p.moderation_hidden_at is null
      and location.is_discoverable
      and location.expires_at > now()
      and not exists (
        select 1 from public.user_blocks blocked
        where (blocked.blocker_id = v_actor and blocked.blocked_id = p.id)
           or (blocked.blocker_id = p.id and blocked.blocked_id = v_actor)
      )
  )
  select candidates.id, candidates.username, candidates.display_name,
         candidates.bio, candidates.avatar_url, candidates.tech_stack,
         candidates.collaboration_roles, candidates.availability_status,
         candidates.is_verified, candidates.distance_km
  from candidates
  where candidates.distance_km <= v_radius
  order by candidates.distance_km asc, candidates.username asc
  limit greatest(1, least(coalesce(p_limit, 12), 50));
end;
$$;

revoke all on function public.search_nearby_developers(integer, integer)
  from public, anon;
grant execute on function public.search_nearby_developers(integer, integer)
  to authenticated;