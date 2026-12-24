-- This grant was applied to the existing project after the platform tables
-- were created. On a fresh database this timestamp sorts before the feature
-- migration; skip here and let the later feature migration grant the roles.
do $grant$
begin
  if to_regclass('public.developer_platform_accounts') is not null then
    execute 'grant select, insert, update, delete on public.developer_platform_accounts to service_role';
  end if;
  if to_regclass('public.developer_platform_stats') is not null then
    execute 'grant select, insert, update, delete on public.developer_platform_stats to service_role';
  end if;
end
$grant$;
