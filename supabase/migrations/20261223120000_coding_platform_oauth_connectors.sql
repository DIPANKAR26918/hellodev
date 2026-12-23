begin;

-- OAuth state is a one-time server-side record. The client only receives the
-- provider authorization URL; it never receives provider client secrets or
-- token-exchange credentials.
create table if not exists public.coding_platform_oauth_states (
  state_hash text primary key check (state_hash ~ '^[0-9a-f]{64}$'),
  user_id uuid not null references auth.users(id) on delete cascade,
  platform text not null
    check (platform in ('codeforces', 'stackoverflow')),
  nonce text not null,
  code_verifier text,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  check (expires_at > created_at),
  check (
    (platform = 'codeforces' and code_verifier is null)
    or (platform = 'stackoverflow' and code_verifier is not null)
  )
);

create index if not exists coding_platform_oauth_states_expiry_idx
  on public.coding_platform_oauth_states (expires_at);

alter table public.coding_platform_oauth_states enable row level security;
revoke all on public.coding_platform_oauth_states from public, anon, authenticated;
grant all on public.coding_platform_oauth_states to service_role;

-- Consume and delete a pending OAuth state atomically. A state can never be
-- replayed, even if the provider callback is requested concurrently.
create or replace function public.consume_coding_platform_oauth_state(
  p_state_hash text
)
returns table (
  user_id uuid,
  platform text,
  nonce text,
  code_verifier text
)
language sql
security definer
set search_path = ''
as $$
  delete from public.coding_platform_oauth_states s
  where s.state_hash = p_state_hash
    and s.expires_at > now()
  returning s.user_id, s.platform, s.nonce, s.code_verifier;
$$;

revoke all on function public.consume_coding_platform_oauth_state(text)
  from public, anon, authenticated;
grant execute on function public.consume_coding_platform_oauth_state(text)
  to service_role;

-- Provider identity can only be claimed after an OAuth/OIDC callback has
-- verified the identity. The old public-handle form is intentionally removed.
revoke insert, update, delete on public.developer_platform_accounts
  from anon, authenticated;
revoke insert (user_id, platform, handle, profile_url),
       update (handle, profile_url, updated_at)
  on public.developer_platform_accounts from anon, authenticated;
grant select on public.developer_platform_accounts to authenticated;

commit;
