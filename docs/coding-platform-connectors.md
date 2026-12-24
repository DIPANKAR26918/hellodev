# Coding platform account connections

HelloDev uses one connection lifecycle for every requested platform:

`Connect → Authorize → Verify → Sync → Connected`

The interface and account storage are shared. Each provider has its own server-side authentication adapter. Flutter receives only an HTTPS authorization URL; it never collects provider passwords, pasted profile URLs, API secrets or OAuth tokens.

## Provider support

| Provider | Status | Authentication / identity proof |
| --- | --- | --- |
| Codeforces | Connectable | OpenID Connect authorization-code flow. The callback validates the signed ID token, issuer, audience and nonce. |
| Stack Overflow | Connectable | OAuth 2.0 authorization-code flow with PKCE. The callback resolves the signed-in account using Stack Exchange `/me`. |
| CodeChef | Connectable after app credentials are configured | OAuth 2.0 authorization-code flow. The callback exchanges the code, calls the authenticated `/users/me` endpoint and verifies the returned username. |
| LeetCode | Not supported | No documented public OAuth/API contract is available for this integration. HelloDev will not use private endpoints, cookies or scraping; LeetCode's Terms prohibit crawling and scraping. |
| GeeksforGeeks | Not supported | No official public account OAuth/API contract could be verified for this integration. Profile URLs and manual handle claims are therefore not accepted as proof. |

Unsupported requested providers remain visible in the same screen with the reason they cannot currently connect. They do not show a fake Connect action. Their adapters can be enabled later without changing the common lifecycle once an official account-identity route is available.

## Server-side token handling

Codeforces and Stack Overflow access tokens are used only to complete their identity checks; stats are fetched through their public APIs.

CodeChef's API requires a bearer token for authenticated profile access. The callback therefore encrypts its access and refresh tokens with AES-256-GCM before storing them in `developer_platform_oauth_credentials`. The database table is not readable or writable by `anon` or `authenticated`; only Edge Functions using the service role can access it. The encryption key exists only as an Edge Function secret. The sync function refreshes an expired CodeChef access token and re-encrypts the rotated credentials. Disconnect removes the encrypted credentials.

The CodeChef token encryption key must be a base64-encoded 32-byte random value. Generate one in PowerShell:

```powershell
$bytes = New-Object byte[] 32
[Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
$tokenKey = [Convert]::ToBase64String($bytes)
```

Never place this key or provider credentials in Flutter, the repository, a `--dart-define`, or client-visible configuration.

## Browser approval and automatic app return

The user starts the flow from HelloDev, which opens the provider's HTTPS authorization page in the external browser. The browser keeps its existing provider session: users who are already signed in can go straight to the provider's approval screen. HelloDev does not collect provider passwords or render a fake authorization page. The actual permission/approval UI is owned by the provider and is shown by its official OAuth endpoint.

After the provider approves the request, the callback verifies the one-time OAuth state, validates the provider identity, and saves the account server-side. It then responds with an HTTP redirect to:

```text
io.hellodev.app://coding-platform/profile/connections?oauth=success&platform=<provider>
```

The Android manifest registers the `coding-platform` callback host, and the existing iOS URL scheme registration accepts the same URI. Flutter routes the user back to Coding account connections and syncs the verified account automatically. Cancellation, expiry and callback failures return to the same screen with a status only. No access token, authorization code, provider password or other credential is placed in the deep link.

## Supabase callback

Default callback URL:

```text
https://uokgzvzlzzcgvlpfogki.supabase.co/functions/v1/coding-platform-oauth-callback
```

Register this exact redirect URL in the Codeforces and CodeChef OAuth applications.

Stack Apps requires the redirect URI to use the application's configured OAuth domain. For Stack Overflow, use a custom domain controlled by HelloDev and route the callback path to the Supabase Edge Function. Configure the same full URL in Stack Apps and the `CODING_PLATFORM_OAUTH_CALLBACK_URL` Edge Function secret.

## Provider app credentials

1. In Codeforces API settings, create an OAuth/OpenID Connect application and register the callback URL. Store its client ID and client secret as Supabase Edge Function secrets.
2. In Stack Apps, register HelloDev, enable Authorization Code with PKCE, configure the redirect domain and callback URL, and create an API key.
3. In CodeChef's OAuth app settings, create an application and register the callback URL. CodeChef's sample application uses `https://api.codechef.com/oauth/authorize` and `https://api.codechef.com/oauth/token`; the authenticated `GET /users/me` endpoint returns the logged-in profile. HelloDev requests the read-only `public` scope.

Set the secrets in PowerShell after the provider applications have been registered:

```powershell
supabase secrets set --project-ref uokgzvzlzzcgvlpfogki `
  CODEFORCES_OIDC_CLIENT_ID="YOUR_CODEFORCES_CLIENT_ID" `
  CODEFORCES_OIDC_CLIENT_SECRET="YOUR_CODEFORCES_CLIENT_SECRET" `
  STACKEXCHANGE_CLIENT_ID="YOUR_STACK_APPS_CLIENT_ID" `
  STACKEXCHANGE_CLIENT_SECRET="YOUR_STACK_APPS_CLIENT_SECRET" `
  STACKEXCHANGE_API_KEY="YOUR_STACK_APPS_API_KEY" `
  CODECHEF_CLIENT_ID="YOUR_CODECHEF_CLIENT_ID" `
  CODECHEF_CLIENT_SECRET="YOUR_CODECHEF_CLIENT_SECRET" `
  CODING_PLATFORM_TOKEN_ENCRYPTION_KEY="$tokenKey" `
  CODING_PLATFORM_OAUTH_CALLBACK_URL="https://YOUR_OWN_DOMAIN/functions/v1/coding-platform-oauth-callback"
```

When using the default Supabase callback domain, omit `CODING_PLATFORM_OAUTH_CALLBACK_URL`. For Stack Overflow, the custom callback domain must be the one registered in Stack Apps. CodeChef needs the encryption key because its API token is retained encrypted for refresh and later stats sync.

## Stats and scoring

Only provider-verified accounts can sync stats or contribute external-platform points. The stats endpoint looks up the saved verified identity; it never accepts a new profile handle as proof of ownership.

CodeChef's API does not guarantee every metric HelloDev displays on other services. Missing difficulty splits or activity-day counts remain zero rather than being estimated. The visible rating, rank and solved-problem totals are sourced from the authenticated CodeChef profile response.

## Deployment

After the migration has passed review, apply the database changes and deploy the Edge Functions:

```powershell
supabase db push --project-ref uokgzvzlzzcgvlpfogki

supabase functions deploy coding-platform-oauth-start --project-ref uokgzvzlzzcgvlpfogki
supabase functions deploy coding-platform-oauth-callback --project-ref uokgzvzlzzcgvlpfogki
supabase functions deploy coding-platform-oauth-disconnect --project-ref uokgzvzlzzcgvlpfogki
supabase functions deploy sync-developer-platform-stats --project-ref uokgzvzlzzcgvlpfogki
```

The callback endpoint is public because the provider calls it directly. It accepts only a one-time state created by the authenticated start endpoint, consumes that state atomically, validates the provider response and then saves the linked account with server-side privileges. Start, disconnect and stats-sync endpoints require a valid HelloDev user session.

## Provider references

- CodeChef sample OAuth application: https://github.com/codechef-org/codechef-sample-app
- CodeChef API client documentation for authenticated `/users/me`: https://github.com/termicoder/codechef-client-lib
- Stack Exchange authentication: https://api.stackexchange.com/docs/authentication
- LeetCode Terms of Service: https://leetcode.com/terms/
