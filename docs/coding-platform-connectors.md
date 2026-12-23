# Coding platform account connections

HelloDev uses a provider-adapter model: every connector has its own authorization method, while the app presents one consistent Connect / Refresh / Disconnect experience. The Flutter app never asks for a profile URL, public handle, password, API secret, or provider access token.

## Supported connectors

| Provider | Authorization | Identity proof |
| --- | --- | --- |
| Codeforces | OpenID Connect authorization-code flow | The callback validates the signed ID token, issuer, audience and nonce. |
| Stack Overflow | OAuth 2.0 authorization-code flow with PKCE | The callback exchanges the code, then resolves the authenticated account with the Stack Exchange `/me` method. |

CodeChef, LeetCode, GeeksforGeeks and HackerRank remain visible as upcoming connectors. They are not allowed to fall back to pasted profile URLs or undocumented scraping. Each needs a supported provider authorization/API contract before it can be enabled.

Provider access tokens are used only during the callback and are not stored. HelloDev stores the verified provider handle, canonical profile URL and verification timestamp. Platform statistics are fetched afterward from the provider's public API. The stats endpoint refuses to sync or award platform points unless the account was already verified by the OAuth callback.

## Supabase callback

Default callback URL:

```text
https://uokgzvzlzzcgvlpfogki.supabase.co/functions/v1/coding-platform-oauth-callback
```

Configure this exact callback URL in the Codeforces OAuth/OIDC app.

Stack Apps requires the redirect URI to be on the application's configured OAuth domain. For Stack Overflow, use a custom domain controlled by HelloDev and route the callback path to the Supabase Edge Function. Configure the same full URL in the app registration and the `CODING_PLATFORM_OAUTH_CALLBACK_URL` Edge Function secret. Do not use a URL that you do not control.

## Provider app credentials

1. In Codeforces API settings, create an OAuth/OpenID Connect application. Add the callback URL above. Store its client ID and client secret in Supabase Edge Function secrets.
2. In Stack Apps, register HelloDev, enable Authorization Code with PKCE, configure the redirect domain and callback URL, and generate an API key. A client secret is optional with PKCE but may also be stored server-side.
3. Never put any of these values in Flutter, the GitHub repository, or a `--dart-define`.

Set secrets in PowerShell after the provider applications have been registered:

```powershell
supabase secrets set --project-ref uokgzvzlzzcgvlpfogki `
  CODEFORCES_OIDC_CLIENT_ID="YOUR_CODEFORCES_CLIENT_ID" `
  CODEFORCES_OIDC_CLIENT_SECRET="YOUR_CODEFORCES_CLIENT_SECRET" `
  STACKEXCHANGE_CLIENT_ID="YOUR_STACK_APPS_CLIENT_ID" `
  STACKEXCHANGE_CLIENT_SECRET="YOUR_STACK_APPS_CLIENT_SECRET" `
  STACKEXCHANGE_API_KEY="YOUR_STACK_APPS_API_KEY" `
  CODING_PLATFORM_OAUTH_CALLBACK_URL="https://YOUR_OWN_DOMAIN/functions/v1/coding-platform-oauth-callback"
```

When the callback uses the default Supabase project domain, omit `CODING_PLATFORM_OAUTH_CALLBACK_URL`. For Stack Overflow, the custom callback domain must be the same one registered in Stack Apps.

## Deployment

Apply the migration and deploy the Edge Functions after the pull request has passed CI:

```powershell
supabase db push --project-ref uokgzvzlzzcgvlpfogki

supabase functions deploy coding-platform-oauth-start --project-ref uokgzvzlzzcgvlpfogki
supabase functions deploy coding-platform-oauth-callback --project-ref uokgzvzlzzcgvlpfogki
supabase functions deploy coding-platform-oauth-disconnect --project-ref uokgzvzlzzcgvlpfogki
supabase functions deploy sync-developer-platform-stats --project-ref uokgzvzlzzcgvlpfogki
supabase functions deploy livekit-room-token --project-ref uokgzvzlzzcgvlpfogki
supabase functions deploy daily-problem-statement --project-ref uokgzvzlzzcgvlpfogki
```

The callback endpoint is public because the provider calls it directly. It accepts only a one-time state created by the authenticated start endpoint, consumes that state atomically, validates the provider response and then saves the linked account with server-side privileges. The start, disconnect and stats endpoints continue to require a valid HelloDev user session.
