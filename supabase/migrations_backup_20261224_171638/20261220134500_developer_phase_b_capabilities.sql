begin;

-- Developer identity, discovery, portfolio and live collaboration capabilities.
alter table public.profiles
  add column if not exists collaboration_roles text[] not null default '{}'::text[],
  add column if not exists availability_status text not null default 'open'
    check (availability_status in ('open', 'selective', 'unavailable'));

create index if not exists profiles_tech_stack_gin_idx
  on public.profiles using gin (tech_stack);
create index if not exists profiles_collaboration_roles_gin_idx
  on public.profiles using gin (collaboration_roles);

-- Verification is intentionally split into a private request and a public,
-- admin-managed badge. A user can request verification but cannot grant it.
create table if not exists public.developer_verification_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  evidence_url text not null check (evidence_url ~* '^https://'),
  notes text not null default '' check (char_length(notes) <= 1200),
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected')),
  reviewed_by uuid references public.profiles(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);
create unique index if not exists developer_verification_one_pending_idx
  on public.developer_verification_requests(user_id) where status = 'pending';
alter table public.developer_verification_requests enable row level security;
revoke all on public.developer_verification_requests from anon, authenticated;
grant select, insert on public.developer_verification_requests to authenticated;
create policy "Developers read their own verification requests"
  on public.developer_verification_requests for select to authenticated
  using (user_id = (select auth.uid()));
create policy "Developers submit their own verification requests"
  on public.developer_verification_requests for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and status = 'pending'
    and reviewed_by is null
    and reviewed_at is null
  );

create table if not exists public.verified_developer_badges (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  verification_type text not null default 'work'
    check (verification_type in ('work', 'identity', 'open_source')),
  verified_at timestamptz not null default now(),
  verified_by uuid references public.profiles(id) on delete set null
);
alter table public.verified_developer_badges enable row level security;
revoke all on public.verified_developer_badges from anon, authenticated;
grant select on public.verified_developer_badges to authenticated;
create policy "Verified developer badges are publicly readable"
  on public.verified_developer_badges for select to authenticated
  using (true);

-- Curated work items give each developer a portfolio independent of their feed.
create table if not exists public.developer_portfolio_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 3 and 100),
  summary text not null default '' check (char_length(summary) <= 1200),
  category text not null default 'project'
    check (category in ('project', 'open_source', 'case_study', 'learning')),
  repository_url text,
  demo_url text,
  tech_stack text[] not null default '{}'::text[],
  is_featured boolean not null default false,
  display_order integer not null default 0 check (display_order between 0 and 1000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (repository_url is not null or demo_url is not null)
);
create index if not exists developer_portfolio_items_owner_idx
  on public.developer_portfolio_items(user_id, is_featured desc, display_order, created_at desc);
alter table public.developer_portfolio_items enable row level security;
revoke all on public.developer_portfolio_items from anon, authenticated;
grant select, insert, update, delete on public.developer_portfolio_items to authenticated;
create policy "Portfolio follows profile visibility"
  on public.developer_portfolio_items for select to authenticated
  using (
    user_id = (select auth.uid())
    or exists (
      select 1 from public.profiles p
      where p.id = user_id and (
        p.is_private = false
        or exists (
          select 1 from public.follows f
          where f.follower_id = (select auth.uid())
            and f.following_id = p.id
            and f.status = 'accepted'
        )
      )
      and not exists (
        select 1 from public.user_blocks b
        where (b.blocker_id = (select auth.uid()) and b.blocked_id = p.id)
           or (b.blocker_id = p.id and b.blocked_id = (select auth.uid()))
      )
    )
  );
create policy "Developers create their own portfolio items"
  on public.developer_portfolio_items for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "Developers update their own portfolio items"
  on public.developer_portfolio_items for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
create policy "Developers delete their own portfolio items"
  on public.developer_portfolio_items for delete to authenticated
  using (user_id = (select auth.uid()));

-- Advanced directory search is executed in SQL so skill and role matching is
-- case-insensitive and block visibility is enforced before rows are returned.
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
security invoker
set search_path = ''
as $function$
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
    and p.id <> (select auth.uid())
    and (
      coalesce(btrim(p_query), '') = ''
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
$function$;
revoke all on function public.search_public_developers(text, text[], text[], text, boolean, integer)
  from public, anon;
grant execute on function public.search_public_developers(text, text[], text[], text, boolean, integer)
  to authenticated;

-- The match endpoint returns only public profiles and suppresses either side
-- of a block relationship. It ranks skill overlap and requested project roles.
create or replace function public.get_developer_collaboration_matches(
  p_project_id uuid,
  p_limit integer default 12
)
returns table (
  user_id uuid,
  username text,
  display_name text,
  avatar_url text,
  bio text,
  tech_stack text[],
  collaboration_roles text[],
  availability_status text,
  is_verified boolean,
  match_score integer,
  matched_skills text[],
  matched_roles text[]
)
language sql
stable
security definer
set search_path = ''
as $function$
  with target_project as (
    select p.id, p.owner_id, p.tech_stack, p.seeking_roles
    from public.builder_projects p
    where p.id = p_project_id
      and (
        p.visibility = 'public'
        or p.owner_id = (select auth.uid())
        or exists (
          select 1 from public.project_members pm
          where pm.project_id = p.id and pm.user_id = (select auth.uid())
        )
      )
  ),
  candidates as (
    select
      p.id,
      p.username,
      p.display_name,
      p.avatar_url,
      p.bio,
      p.tech_stack,
      p.collaboration_roles,
      p.availability_status,
      exists (
        select 1 from public.verified_developer_badges v where v.user_id = p.id
      ) as is_verified,
      skill_role_overlap.skills,
      skill_role_overlap.roles
    from target_project target
    join public.profiles p on p.is_private = false
    cross join lateral (
      select
        coalesce(array(
          select lower(value) from unnest(p.tech_stack) as value
          intersect
          select lower(value) from unnest(target.tech_stack) as value
        ), '{}'::text[]) as skills,
        coalesce(array(
          select lower(value) from unnest(p.collaboration_roles) as value
          intersect
          select lower(value) from unnest(target.seeking_roles) as value
        ), '{}'::text[]) as roles
    ) skill_role_overlap
    where p.id <> (select auth.uid())
      and p.id <> target.owner_id
      and p.availability_status <> 'unavailable'
      and not exists (
        select 1 from public.project_members pm
        where pm.project_id = target.id and pm.user_id = p.id
      )
      and not exists (
        select 1 from public.user_blocks b
        where (b.blocker_id = (select auth.uid()) and b.blocked_id = p.id)
           or (b.blocker_id = p.id and b.blocked_id = (select auth.uid()))
      )
      and (cardinality(skill_role_overlap.skills) > 0 or cardinality(skill_role_overlap.roles) > 0)
  )
  select
    c.id,
    c.username,
    c.display_name,
    c.avatar_url,
    c.bio,
    c.tech_stack,
    c.collaboration_roles,
    c.availability_status,
    c.is_verified,
    (
      cardinality(c.skills) * 10
      + cardinality(c.roles) * 15
      + case when c.is_verified then 5 else 0 end
      + case when c.availability_status = 'open' then 3 else 0 end
    )::integer as match_score,
    c.skills,
    c.roles
  from candidates c
  order by match_score desc, c.username asc
  limit greatest(1, least(coalesce(p_limit, 12), 30));
$function$;
revoke all on function public.get_developer_collaboration_matches(uuid, integer) from public, anon;
grant execute on function public.get_developer_collaboration_matches(uuid, integer) to authenticated;

-- Public live sessions support pair-programming and hosted coding demos.
create table if not exists public.developer_sessions (
  id uuid primary key default gen_random_uuid(),
  host_id uuid not null references public.profiles(id) on delete cascade,
  project_id uuid references public.builder_projects(id) on delete set null,
  title text not null check (char_length(btrim(title)) between 5 and 100),
  description text not null default '' check (char_length(description) <= 1600),
  session_kind text not null check (session_kind in ('pair_programming', 'live_coding')),
  programming_language text not null default 'text' check (char_length(programming_language) between 1 and 40),
  visibility text not null default 'public' check (visibility in ('public', 'invite_only')),
  status text not null default 'live' check (status in ('live', 'ended')),
  code_content text not null default '' check (char_length(code_content) <= 200000),
  code_version integer not null default 0 check (code_version >= 0),
  started_at timestamptz not null default now(),
  ended_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists developer_sessions_discovery_idx
  on public.developer_sessions(status, created_at desc)
  where visibility = 'public';
create index if not exists developer_sessions_host_idx
  on public.developer_sessions(host_id, created_at desc);

create table if not exists public.developer_session_participants (
  session_id uuid not null references public.developer_sessions(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'participant' check (role in ('host', 'participant')),
  joined_at timestamptz not null default now(),
  primary key (session_id, user_id)
);
create index if not exists developer_session_participants_user_idx
  on public.developer_session_participants(user_id, joined_at desc);

create table if not exists public.developer_session_messages (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.developer_sessions(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 2000),
  created_at timestamptz not null default now()
);
create index if not exists developer_session_messages_timeline_idx
  on public.developer_session_messages(session_id, created_at desc);

create or replace function public.is_developer_session_participant(p_session_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.developer_session_participants p
    where p.session_id = p_session_id
      and p.user_id = (select auth.uid())
  );
$function$;
revoke all on function public.is_developer_session_participant(uuid) from public, anon;
grant execute on function public.is_developer_session_participant(uuid) to authenticated;

create or replace function public.add_developer_session_host()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  insert into public.developer_session_participants(session_id, user_id, role)
  values (new.id, new.host_id, 'host')
  on conflict (session_id, user_id) do nothing;
  return new;
end;
$function$;
revoke all on function public.add_developer_session_host() from public, anon, authenticated;
drop trigger if exists add_developer_session_host on public.developer_sessions;
create trigger add_developer_session_host
  after insert on public.developer_sessions
  for each row execute function public.add_developer_session_host();

create or replace function public.set_developer_session_updated_at()
returns trigger language plpgsql set search_path = ''
as $function$
begin
  new.updated_at := now();
  return new;
end;
$function$;
revoke all on function public.set_developer_session_updated_at() from public, anon, authenticated;
drop trigger if exists set_developer_session_updated_at on public.developer_sessions;
create trigger set_developer_session_updated_at
  before update on public.developer_sessions
  for each row execute function public.set_developer_session_updated_at();

alter table public.developer_sessions enable row level security;
revoke all on public.developer_sessions from anon, authenticated;
grant select, insert on public.developer_sessions to authenticated;
grant update (title, description, status, ended_at) on public.developer_sessions to authenticated;
create policy "Public live sessions and their participants are visible"
  on public.developer_sessions for select to authenticated
  using (
    (visibility = 'public' and status = 'live')
    or host_id = (select auth.uid())
    or public.is_developer_session_participant(id)
  );
create policy "Developers host their own coding sessions"
  on public.developer_sessions for insert to authenticated
  with check (host_id = (select auth.uid()));
create policy "Hosts manage their coding sessions"
  on public.developer_sessions for update to authenticated
  using (host_id = (select auth.uid()))
  with check (host_id = (select auth.uid()));

alter table public.developer_session_participants enable row level security;
revoke all on public.developer_session_participants from anon, authenticated;
grant select, insert, delete on public.developer_session_participants to authenticated;
create policy "Participants are visible to session members"
  on public.developer_session_participants for select to authenticated
  using (
    user_id = (select auth.uid())
    or public.is_developer_session_participant(session_id)
    or exists (
      select 1 from public.developer_sessions s
      where s.id = session_id and s.visibility = 'public' and s.status = 'live'
    )
  );
create policy "Developers join public live sessions"
  on public.developer_session_participants for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and role = 'participant'
    and exists (
      select 1 from public.developer_sessions s
      where s.id = session_id and s.visibility = 'public' and s.status = 'live'
    )
  );
create policy "Participants can leave a session"
  on public.developer_session_participants for delete to authenticated
  using (user_id = (select auth.uid()) and role = 'participant');

alter table public.developer_session_messages enable row level security;
revoke all on public.developer_session_messages from anon, authenticated;
grant select, insert, delete on public.developer_session_messages to authenticated;
create policy "Session messages are visible to participants"
  on public.developer_session_messages for select to authenticated
  using (public.is_developer_session_participant(session_id));
create policy "Participants send session messages"
  on public.developer_session_messages for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and public.is_developer_session_participant(session_id)
    and exists (
      select 1 from public.developer_sessions s
      where s.id = session_id and s.status = 'live'
    )
  );
create policy "Authors can delete their session messages"
  on public.developer_session_messages for delete to authenticated
  using (
    sender_id = (select auth.uid())
    and public.is_developer_session_participant(session_id)
  );

create or replace function public.update_developer_session_code(
  p_session_id uuid,
  p_code text,
  p_expected_version integer
)
returns integer
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_version integer;
begin
  if auth.uid() is null then
    raise exception 'Sign in to edit the shared code.' using errcode = '42501';
  end if;
  if char_length(coalesce(p_code, '')) > 200000 then
    raise exception 'The shared code is too large.' using errcode = '22001';
  end if;
  if not exists (
    select 1 from public.developer_session_participants p
    where p.session_id = p_session_id and p.user_id = auth.uid()
  ) then
    raise exception 'Join the session before editing its code.' using errcode = '42501';
  end if;

  update public.developer_sessions
  set code_content = coalesce(p_code, ''),
      code_version = code_version + 1
  where id = p_session_id
    and status = 'live'
    and code_version = p_expected_version
  returning code_version into v_version;

  if v_version is null then
    if not exists (
      select 1 from public.developer_sessions
      where id = p_session_id and status = 'live'
    ) then
      raise exception 'This coding session has ended.' using errcode = '55000';
    end if;
    raise exception 'The shared code changed elsewhere. Reload the latest version before saving.' using errcode = '40001';
  end if;
  return v_version;
end;
$function$;
revoke all on function public.update_developer_session_code(uuid, text, integer) from public, anon;
grant execute on function public.update_developer_session_code(uuid, text, integer) to authenticated;

-- Enable database-change feeds for real-time room updates when the publication
-- is available in this Supabase project. This is idempotent on re-application.
do $publication$
declare
  table_name text;
begin
  if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    return;
  end if;

  foreach table_name in array array[
    'developer_sessions',
    'developer_session_participants',
    'developer_session_messages'
  ] loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = table_name
    ) then
      execute format('alter publication supabase_realtime add table public.%I', table_name);
    end if;
  end loop;
end;
$publication$;

commit;
