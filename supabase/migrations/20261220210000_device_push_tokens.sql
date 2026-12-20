begin;

create table if not exists public.device_push_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  token text not null check (char_length(token) between 20 and 4096),
  platform text not null check (platform in ('android', 'ios')),
  updated_at timestamptz not null default now(),
  unique (user_id, token)
);

create index if not exists device_push_tokens_user_idx
  on public.device_push_tokens (user_id, updated_at desc);

alter table public.device_push_tokens enable row level security;
revoke all on table public.device_push_tokens from anon, authenticated;
grant select, insert, update, delete on table public.device_push_tokens
  to authenticated;

create policy "Users can manage only their own push devices"
  on public.device_push_tokens
  for all
  to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

commit;
