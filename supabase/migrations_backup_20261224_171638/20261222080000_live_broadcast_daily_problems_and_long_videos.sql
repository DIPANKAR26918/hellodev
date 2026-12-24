begin;

-- Long videos use a distinct post format while staying in the Reels discovery
-- surface. Short vertical videos continue to use the existing 'reel' format.
alter table public.posts
  drop constraint if exists posts_post_format_allowed;
alter table public.posts
  add constraint posts_post_format_allowed
  check (post_format in ('post', 'reel', 'video'));

alter table public.creator_drafts
  drop constraint if exists creator_drafts_format_allowed;
alter table public.creator_drafts
  add constraint creator_drafts_format_allowed
  check (post_format in ('post', 'reel', 'video'));

alter table public.creator_drafts
  drop constraint if exists creator_drafts_video_media_check;
alter table public.creator_drafts
  add constraint creator_drafts_video_media_check
  check (
    post_format = 'post'
    or (
      jsonb_typeof(media) = 'array'
      and jsonb_array_length(media) = 1
      and media->0->>'media_type' = 'video'
    )
  );

-- LiveKit publishes a room-composite HLS stream for mobile viewers. Web viewers
-- keep the low-latency WebRTC path so desktop screen sharing stays responsive.
alter table public.developer_sessions
  add column if not exists live_egress_id text,
  add column if not exists broadcast_status text not null default 'offline',
  add column if not exists playback_url text,
  add column if not exists broadcast_started_at timestamptz,
  add column if not exists broadcast_ended_at timestamptz;

alter table public.developer_sessions
  drop constraint if exists developer_sessions_broadcast_status_check;
alter table public.developer_sessions
  add constraint developer_sessions_broadcast_status_check
  check (broadcast_status in ('offline', 'starting', 'live', 'stopping', 'ended', 'failed'));

create index if not exists developer_sessions_live_broadcast_idx
  on public.developer_sessions (broadcast_status, created_at desc)
  where status = 'live';

-- A dedicated public-read bucket serves HLS manifests and segments. Only the
-- server-side LiveKit Egress process writes via the S3-compatible API key.
insert into storage.buckets (id, name, public, file_size_limit)
values ('live-broadcasts', 'live-broadcasts', true, 536870912)
on conflict (id) do update
set public = true,
    file_size_limit = excluded.file_size_limit;

-- The daily problem catalog stores only public identifiers, tags, ratings and
-- a source link. No external problem statement or editorial content is copied.
create table if not exists public.daily_coding_problems (
  id uuid primary key default gen_random_uuid(),
  source text not null check (source in ('codeforces')),
  source_problem_id text not null check (
    char_length(btrim(source_problem_id)) between 1 and 100
  ),
  problem_date date not null default (now() at time zone 'utc')::date,
  name text not null check (char_length(btrim(name)) between 1 and 240),
  source_url text not null check (source_url ~ '^https://'),
  rating integer check (rating is null or rating between 0 and 5000),
  tags text[] not null default '{}',
  solved_count bigint not null default 0 check (solved_count >= 0),
  featured_score numeric(12, 4) not null default 0,
  source_order integer not null default 0,
  is_active boolean not null default true,
  metadata jsonb not null default '{}'::jsonb,
  fetched_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  unique (source, source_problem_id, problem_date)
);

create index if not exists daily_coding_problems_date_rank_idx
  on public.daily_coding_problems (problem_date, is_active, featured_score desc);
create index if not exists daily_coding_problems_source_date_idx
  on public.daily_coding_problems (source, problem_date, source_order);

alter table public.daily_coding_problems enable row level security;
revoke all on public.daily_coding_problems from anon, authenticated;
grant select on public.daily_coding_problems to anon, authenticated;
drop policy if exists "Anyone can read active daily coding problems"
  on public.daily_coding_problems;
create policy "Anyone can read active daily coding problems"
  on public.daily_coding_problems
  for select to anon, authenticated
  using (is_active = true and problem_date >= (now() at time zone 'utc')::date - 7);

create table if not exists public.daily_problem_drafts (
  id uuid primary key default gen_random_uuid(),
  problem_id uuid not null references public.daily_coding_problems(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  language text not null default 'python',
  source_code text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (problem_id, user_id),
  constraint daily_problem_drafts_language_check
    check (char_length(btrim(language)) between 1 and 40),
  constraint daily_problem_drafts_code_size_check
    check (octet_length(source_code) <= 200000)
);

create index if not exists daily_problem_drafts_user_updated_idx
  on public.daily_problem_drafts (user_id, updated_at desc);

alter table public.daily_problem_drafts enable row level security;
revoke all on public.daily_problem_drafts from anon, authenticated;
grant select, insert, update, delete on public.daily_problem_drafts to authenticated;
drop policy if exists "Developers manage their own daily problem drafts"
  on public.daily_problem_drafts;
create policy "Developers manage their own daily problem drafts"
  on public.daily_problem_drafts
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create table if not exists public.daily_problem_source_clicks (
  id uuid primary key default gen_random_uuid(),
  problem_id uuid not null references public.daily_coding_problems(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  clicked_at timestamptz not null default now()
);

create index if not exists daily_problem_source_clicks_problem_date_idx
  on public.daily_problem_source_clicks (problem_id, clicked_at desc);
alter table public.daily_problem_source_clicks enable row level security;
revoke all on public.daily_problem_source_clicks from anon, authenticated;
grant insert, select on public.daily_problem_source_clicks to authenticated;
drop policy if exists "Developers record their own source clicks"
  on public.daily_problem_source_clicks;
create policy "Developers record their own source clicks"
  on public.daily_problem_source_clicks
  for insert to authenticated
  with check (user_id = (select auth.uid()));
drop policy if exists "Developers read their own source clicks"
  on public.daily_problem_source_clicks;
create policy "Developers read their own source clicks"
  on public.daily_problem_source_clicks
  for select to authenticated
  using (user_id = (select auth.uid()));

commit;
