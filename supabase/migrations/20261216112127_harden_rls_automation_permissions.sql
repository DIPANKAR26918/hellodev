-- The hosted project has an optional public-schema RLS event-trigger helper.
-- Keep this migration portable to local stacks where that helper may not exist.
do $migration$
begin
  if to_regprocedure('public.rls_auto_enable()') is not null then
    execute 'revoke execute on function public.rls_auto_enable() from public, anon, authenticated';
  end if;
end
$migration$;
