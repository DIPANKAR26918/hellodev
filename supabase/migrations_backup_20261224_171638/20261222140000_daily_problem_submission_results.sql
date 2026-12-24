begin;

create table if not exists public.daily_problem_submissions (
  id uuid primary key default gen_random_uuid(),
  problem_id uuid not null
    references public.daily_coding_problems(id) on delete cascade,
  user_id uuid not null
    references public.profiles(id) on delete cascade,
  platform text not null default 'codeforces'
    check (platform = 'codeforces'),
  platform_handle text not null
    check (char_length(btrim(platform_handle)) between 1 and 100),
  source_submission_id bigint not null,
  programming_language text not null default 'Unknown'
    check (char_length(programming_language) between 1 and 160),
  verdict text not null default 'TESTING'
    check (char_length(verdict) between 1 and 80),
  time_consumed_ms integer not null default 0
    check (time_consumed_ms >= 0),
  memory_consumed_bytes bigint not null default 0
    check (memory_consumed_bytes >= 0),
  submitted_at timestamptz not null,
  source_url text not null check (source_url ~ '^https://'),
  synced_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  unique (user_id, problem_id, source_submission_id)
);

create index if not exists daily_problem_submissions_user_problem_idx
  on public.daily_problem_submissions (user_id, problem_id, submitted_at desc);

alter table public.daily_problem_submissions enable row level security;
revoke all on public.daily_problem_submissions from anon, authenticated;
grant select on public.daily_problem_submissions to authenticated;
grant all on public.daily_problem_submissions to service_role;

drop policy if exists "Developers read their own daily problem submissions"
  on public.daily_problem_submissions;
create policy "Developers read their own daily problem submissions"
  on public.daily_problem_submissions
  for select to authenticated
  using (user_id = (select auth.uid()));

commit;
