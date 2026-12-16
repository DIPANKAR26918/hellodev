# Authentication and developer identity

## Authentication model

HelloDev supports email/password accounts through Supabase Auth. Session persistence and token refresh are handled by `supabase_flutter`. GoRouter refreshes when the Supabase auth-state stream emits; unauthenticated users are redirected to `/auth`.

Signup collects a display name, unique username, email, and password. Email addresses remain in `auth.users`. A database trigger creates the corresponding public profile. When email confirmation is enabled, the UI asks users to confirm their address before signing in.

Password recovery sends an email and returns the user to `/reset-password`. The native callback scheme is `io.hellodev.app://login-callback/`; the recovery URL is `io.hellodev.app://login-callback/reset-password`. Both must be added to the Supabase Auth redirect allow-list. The Android intent filter and iOS URL scheme are registered in their platform manifests. Web uses path-based URLs.

## Public profile model

`public.profiles` is keyed by `auth.users.id` with cascade deletion. Its columns include:

- `username`: unique, lowercase, 3–20 characters; letters, numbers, and underscores only.
- `display_name`: required, up to 60 characters.
- `bio`: optional text, maximum 280 characters.
- `avatar_url`, `github_url`, `website_url`: optional URLs.
- `tech_stack`: an array of public technology labels.
- `created_at`, `updated_at`: database-managed timestamps.

Only public identity fields are stored here. Email, password, auth metadata, and session information do not belong in this table.

## Row Level Security

RLS is enabled on `public.profiles`.

- `anon` and `authenticated` may read public profiles.
- Only authenticated users may insert a profile whose `id` equals `auth.uid()`.
- Only the profile owner may update it. The update policy checks `auth.uid() = id` in both `USING` and `WITH CHECK`.
- There is no client delete policy. Account deletion will be handled through a separate account lifecycle workflow.

The auth trigger runs with a fixed empty search path. It inserts a profile from signup metadata, uses a generated fallback username if metadata is missing or malformed, and revokes direct execute rights from API roles. User-editable metadata is used only to populate display fields, never for authorization.

## Operational configuration

Enable the Email provider in Supabase Auth. Add the native callback and recovery URLs to **Authentication → URL Configuration → Redirect URLs**. Add the deployed web origin and its reset path for web releases. Configure production SMTP before broad user onboarding.
