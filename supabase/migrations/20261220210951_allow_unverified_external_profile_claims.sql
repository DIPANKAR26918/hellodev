drop index if exists public.developer_platform_accounts_handle_idx;
create index if not exists developer_platform_accounts_handle_idx
  on public.developer_platform_accounts(platform, lower(handle));;
