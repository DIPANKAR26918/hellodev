begin;

-- The stop-live-broadcast Edge Function authenticates the host itself and
-- performs a narrowly scoped update under service_role. It needs explicit
-- grants even though service_role bypasses row-level security.
grant select, update on table public.developer_sessions to service_role;

-- Precise coordinates are private operational data. They are never returned
-- from the public discovery RPC; only a coarse distance bucket is exposed.
create table if not exists public.developer_location_presence (
  user_id uuid primary key references auth.users(id) on delete cascade,
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  is_discoverable boolean not null default false,
  updated_at timestamptz not null default now(),
  expires_at timestamptz not null
);

alter table public.developer_location_presence enable row level security;
revoke all on table public.developer_location_presence from public, anon, authenticated;
grant all on table public.developer_location_presence to service_role;

create or replace function public.set_my_nearby_discovery_location(
  p_latitude double precision,
  p_longitude double precision,
  p_discoverable boolean default true
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
begin
  if v_actor is null then
    raise exception 'Sign in to update nearby discovery.';
  end if;

  if not coalesce(p_discoverable, false) then
    delete from public.developer_location_presence
    where user_id = v_actor;
    return false;
  end if;

  if p_latitude is null or p_longitude is null
     or p_latitude not between -90 and 90
     or p_longitude not between -180 and 180 then
    raise exception 'A valid location is required.';
  end if;

  insert into public.developer_location_presence (
    user_id, latitude, longitude, is_discoverable, updated_at, expires_at
  )
  values (
    v_actor, p_latitude, p_longitude, true, now(), now() + interval '24 hours'
  )
  on conflict (user_id) do update
    set latitude = excluded.latitude,
        longitude = excluded.longitude,
        is_discoverable = true,
        updated_at = now(),
        expires_at = now() + interval '24 hours';

  return true;
end;
$$;

revoke all on function public.set_my_nearby_discovery_location(double precision, double precision, boolean)
  from public, anon;
grant execute on function public.set_my_nearby_discovery_location(double precision, double precision, boolean)
  to authenticated;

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
        select 1
        from public.verified_developer_badges badge
        where badge.user_id = p.id
      ) as is_verified,
      round(
        6371.0 * acos(
          greatest(-1.0, least(1.0,
            sin(radians(v_lat)) * sin(radians(location.latitude))
            + cos(radians(v_lat)) * cos(radians(location.latitude))
            * cos(radians(location.longitude - v_lon))
          ))
        )
      )::integer as distance_km
    from public.developer_location_presence location
    join public.profiles p on p.id = location.user_id
    where p.id <> v_actor
      and p.is_private = false
      and p.moderation_hidden_at is null
      and location.is_discoverable
      and location.expires_at > now()
      and not exists (
        select 1
        from public.user_blocks blocked
        where (blocked.blocker_id = v_actor and blocked.blocked_id = p.id)
           or (blocked.blocker_id = p.id and blocked.blocked_id = v_actor)
      )
  )
  select
    candidates.id,
    candidates.username,
    candidates.display_name,
    candidates.bio,
    candidates.avatar_url,
    candidates.tech_stack,
    candidates.collaboration_roles,
    candidates.availability_status,
    candidates.is_verified,
    candidates.distance_km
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

-- Developer search accepts either a username/name/bio query or a full profile
-- UUID. This keeps the old ID-search use case while moving the search UI to
-- the main Search destination.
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
      or concat_ws(' ', p.username, p.display_name, p.bio)
        ilike '%' || btrim(p_query) || '%'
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

commit;
