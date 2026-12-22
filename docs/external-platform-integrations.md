# External coding-platform integrations

HelloDev does not use one shared login or authorization protocol for every coding site. Each provider must approve a separately registered HelloDev client and define which user data its API allows.

## Current app behavior

| Provider | Current integration path | What HelloDev can reliably read | Ownership proof |
| --- | --- | --- | --- |
| Codeforces | Public profile handle + official public API | Rating, contests, recent submissions, verdict, language, time and memory fields exposed by `user.status` | Not provided by the current public-handle link. Do not grant verified-contribution rewards from it. |
| Stack Overflow | Public numeric user ID/profile URL + Stack Exchange API | Public reputation, answer count and question count | Not provided by the current public-profile link. OAuth 2.0 is available after registering a Stack Apps application. |
| CodeChef | OAuth/API integration is possible, but no HelloDev provider client is configured | Not enabled in this build | Requires a registered CodeChef app, server-side credentials, callback handling and a secure token store. |
| LeetCode | No documented public personal OAuth/API flow is configured | Not enabled as a supported connection | A pasted handle is not authentication. Do not build around undocumented scraping. |
| GeeksforGeeks | No documented official public account API/OAuth client is configured | Not enabled | Requires an official provider integration; do not scrape private pages. |
| HackerRank | Publicly described APIs target HackerRank for Work/enterprise workflows | Not enabled for consumer profiles | A Work API token is not a personal consumer OAuth connection. |

## Why the current UI says “Link”, not “Sign in with provider”

Codeforces' official API allows anonymous requests for public profile and submission data. Its authenticated API is a provider-specific API-key/signature scheme, not a normal OAuth login. Stack Exchange supports OAuth 2.0, but HelloDev still needs a registered Stack Apps client ID and server-only client secret to identify the signed-in account.

CodeChef publishes an OAuth sample app. HelloDev still needs its own approved provider client credentials and a backend callback/token lifecycle before that button can be safely enabled. LeetCode's Terms of Service prohibit crawling/scraping/spidering; the app should not treat an undocumented GraphQL endpoint as a supported account-connection contract. GeeksforGeeks does not currently have an official public OAuth/API integration configured here. HackerRank's published Work API is an enterprise workflow API rather than an individual competitive-programming account OAuth flow.

## Security and rewards

- Never ask a developer to paste their provider password into HelloDev.
- OAuth client secrets and provider access/refresh tokens must live only in Supabase Edge Function secrets or a service-role-only credential table. They must never be bundled into Flutter or returned to an authenticated client.
- Use a cryptographically random, single-use `state` value for each OAuth attempt; validate it in the callback; store tokens encrypted or in a service-role-only table; provide disconnect/revoke behavior.
- A public handle can point at somebody else's account. Public stats and submission records are therefore marked as unverified. Do not issue verified XP or badges until HelloDev proves account ownership using a provider-approved OAuth identity or a provider-supported challenge.
- Provider-specific rate limits and attribution/terms apply. Cache public stats and avoid polling on every profile view.

## Enabling a real OAuth provider

1. Register HelloDev as an application with the provider and set its exact HTTPS callback URL.
2. Add the provider client ID and client secret to Supabase Edge Function secrets; never store them in source control.
3. Implement the provider's authorization-code flow, `state` validation, token exchange, identity lookup, refresh/revoke handling and an explicit disconnect action.
4. Persist only the provider account ID and the minimum required token material in a table inaccessible to `anon` and `authenticated` roles. Expose safe connection metadata through a user-scoped RPC or Edge Function.
5. Verify that the provider account ID matches the account being linked before any verified reward is credited.
