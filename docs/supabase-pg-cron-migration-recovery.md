# Recovering the HelloDev Supabase Cron migration

The migration `20261222100000_live_chat_and_daily_problem_scheduler.sql` uses the Supabase-managed `pg_cron` extension to schedule the daily coding-problem sync.

## Why the previous push failed

The production database already had `pg_cron` enabled. Running `CREATE EXTENSION IF NOT EXISTS pg_cron` again can still execute Supabase's extension setup/privilege hooks. On this project, that hook failed with a dependent-privilege error even though the extension was already installed.

The migration therefore checks that the existing managed Cron installation is usable instead of attempting to install it again. It verifies:

- `pg_cron` is registered in `pg_catalog.pg_extension`.
- `cron.job` exists.
- `cron.schedule(text,text,text)` is available.

The migration still installs `pg_net`, which was available but not installed in the production database when this issue was investigated.

## Apply the migration

Run these commands from the repository root in PowerShell:

```powershell
supabase db push --dry-run --remote
supabase db push --remote
supabase migration list --remote
```

The dry run should list the pending migration before the actual push. After the push, confirm that `20261222100000` appears in the remote migration history.

Do not use `DROP EXTENSION pg_cron` as a workaround. Disabling Supabase Cron permanently deletes its scheduled jobs.

## Verify the scheduled job

After the migration succeeds, inspect the job:

```sql
select jobid, jobname, schedule, command, active
from cron.job
where jobname = 'hellodev-daily-problem-sync';
```

The expected schedule is `5 0 * * *` (00:05 UTC / 05:35 India Standard Time).

The Vault secret `hellodev_daily_problem_sync_key` must also be configured before the scheduled invocation can authenticate to the Edge Function. Never commit the service-role key to the repository or place it in Flutter/client code.
