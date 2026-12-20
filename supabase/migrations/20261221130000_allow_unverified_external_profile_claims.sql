-- External handles are self-declared until OAuth/ownership verification exists.
-- Do not allow one account claim to reserve a handle and block its actual owner.
drop index if exists public.developer_platform_accounts_handle_idx;
create index if not exists developer_platform_accounts_handle_idx
  on public.developer_platform_accounts(platform, lower(handle));
