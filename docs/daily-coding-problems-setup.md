# Daily coding problem feed

HelloDev's daily problem feed is server-synchronised. It does not depend on a user's phone being open and needs no daily editorial work.

## First source: Codeforces

The Edge Function calls the official problemset.problems API once per run. It uses contest recency, public solved-count statistics, rating and tag diversity to select a small daily set. It stores only the problem name, contest/index, rating, tags, solved count and canonical source URL. It does not copy problem statements, editorials or test data.

The app's editor saves a private draft in HelloDev. The original problem statement, code submission, compilation and official verdict remain on Codeforces. HelloDev does not claim to run a competitive-programming judge.

LeetCode is not included in this automatic crawler: its Terms of Service prohibit crawling, scraping and spidering. Add another provider only through an official API, written permission or a partner feed.

## Deploy

```powershell
supabase db push --remote
supabase functions deploy sync-daily-coding-problems --project-ref uokgzvzlzzcgvlpfogki
```

The Edge Function uses the server-side SUPABASE_SERVICE_ROLE_KEY. Neither key is shipped in Flutter.

## One-time Vault setup

The migration installs pg_net and schedules the sync daily at 00:05 UTC (05:35 India time). Store the project's legacy service_role JWT key in Vault once:

```sql
select vault.create_secret(
  '<your legacy service_role key>',
  'hellodev_daily_problem_sync_key',
  'HelloDev daily coding problem scheduler'
);
```

Find it in Supabase Dashboard → Project Settings → API Keys → Legacy API Keys → service_role. Do not paste it into GitHub, Flutter, an issue, or a chat. If you rotate the key, update the Vault secret with the same name.

The cron job sends this JWT in both the apikey and Authorization: Bearer headers. The Edge Gateway verifies the JWT signature (verify_jwt = true), and the function additionally requires the verified JWT's role claim to be service_role. There is no separate custom-header comparison against the Edge Function environment, so a mismatch between an internal env var and the Vault value cannot cause the previous handler-level 401.

To populate the first day's feed immediately after saving the Vault secret, run this once in the Supabase SQL Editor:

```sql
select private.invoke_hellodev_daily_problem_sync();
```

Then inspect the last HTTP response:

```sql
select status_code, left(content, 500) as response, error_msg, created
from net._http_response
order by created desc
limit 5;
```

The scheduled job continues to refresh the feed daily without a manual trigger.

## Commercial attribution

HelloDev records source click-throughs for measurement. It does not claim or fabricate referral commissions. Traffic alone does not create a commission entitlement; revenue sharing requires an explicit affiliate or partnership agreement and any tracking parameters supplied by that partner. Add partner attribution only when the source provides an approved programme.
