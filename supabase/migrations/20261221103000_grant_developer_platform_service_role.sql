-- The platform sync Edge Function writes these rows with service_role.
-- RLS remains enabled; service_role is only used on the server-side Edge Function.
grant select, insert, update, delete
  on public.developer_platform_accounts to service_role;
grant select, insert, update, delete
  on public.developer_platform_stats to service_role;
