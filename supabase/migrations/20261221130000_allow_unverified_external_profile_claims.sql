-- Handles are self-declared, not ownership-verified. Do not let one user
-- reserve another developer's external handle before verification exists.
drop index if exists public.developer_platform_accounts_handle_idx;
create index if not exists developer_platform_accounts_handle_idx
  on public.developer_platform_accounts(platform, lower(handle));
