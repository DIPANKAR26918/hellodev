-- The authenticated client can only read public profile metrics. The server-only
-- Edge Function uses service_role to write validated profile snapshots.
grant select, insert, update, delete
  on public.developer_platform_accounts to service_role;
grant select, insert, update, delete
  on public.developer_platform_stats to service_role;
