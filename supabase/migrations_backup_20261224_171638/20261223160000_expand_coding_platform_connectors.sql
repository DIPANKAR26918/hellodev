begin;

-- Extend the shared account and stats contract with CodeChef. The other
-- unsupported providers remain intentionally absent until their owners offer
-- a supported account-identity and data API.
alter table public.developer_platform_accounts
  drop constraint if exists developer_platform_accounts_platform_check;
alter table public.developer_platform_accounts
  add constraint developer_platform_accounts_platform_check
  check (platform in ('leetcode', 'codeforces', 'stackoverflow', 'codechef'));

alter table public.developer_platform_stats
  drop constraint if exists developer_platform_stats_platform_check;
alter table public.developer_platform_stats
  add constraint developer_platform_stats_platform_check
  check (platform in ('leetcode', 'codeforces', 'stackoverflow', 'codechef'));

alter table public.coding_platform_oauth_states
  drop constraint if exists coding_platform_oauth_states_platform_check;
alter table public.coding_platform_oauth_states
  add constraint coding_platform_oauth_states_platform_check
  check (platform in ('codeforces', 'stackoverflow', 'codechef'));

-- Replace the original PKCE-only state invariant. CodeChef and Codeforces use
-- a confidential authorization-code/OIDC adapter; Stack Exchange uses PKCE.
do $$
declare
  state_check record;
begin
  for state_check in
    select conname
    from pg_constraint
    where conrelid = 'public.coding_platform_oauth_states'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) like '%code_verifier%'
  loop
    execute format(
      'alter table public.coding_platform_oauth_states drop constraint %I',
      state_check.conname
    );
  end loop;
end;
$$;

alter table public.coding_platform_oauth_states
  add constraint coding_platform_oauth_states_code_verifier_check
  check (
    (platform in ('codeforces', 'codechef') and code_verifier is null)
    or (platform = 'stackoverflow' and code_verifier is not null)
  );

-- CodeChef API access requires OAuth bearer tokens. Persist only AES-GCM
-- ciphertext generated in Edge Functions; plaintext tokens and the encryption
-- key are never exposed to authenticated clients or stored in this table.
create table if not exists public.developer_platform_oauth_credentials (
  user_id uuid not null references auth.users(id) on delete cascade,
  platform text not null check (platform = 'codechef'),
  access_token_ciphertext text not null,
  access_token_iv text not null,
  refresh_token_ciphertext text,
  refresh_token_iv text,
  token_expires_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, platform),
  check (
    (refresh_token_ciphertext is null and refresh_token_iv is null)
    or
    (refresh_token_ciphertext is not null and refresh_token_iv is not null)
  )
);

alter table public.developer_platform_oauth_credentials enable row level security;
revoke all on public.developer_platform_oauth_credentials
  from public, anon, authenticated;
grant select, insert, update, delete
  on public.developer_platform_oauth_credentials to service_role;

commit;
