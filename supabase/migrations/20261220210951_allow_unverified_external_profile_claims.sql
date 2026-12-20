-- This migration was applied after the platform tables existed in the live project.
-- On a clean install it sorts before the feature schema, so skip here; the
-- forward migration after the schema performs the same index change.
do $migration$
begin
  if to_regclass('public.developer_platform_accounts') is not null then
    execute 'drop index if exists public.developer_platform_accounts_handle_idx';
    execute 'create index if not exists developer_platform_accounts_handle_idx on public.developer_platform_accounts(platform, lower(handle))';
  end if;
end
$migration$;
