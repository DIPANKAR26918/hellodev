# Supabase setup

HelloDev uses the Supabase project configured in `lib/core/config/app_config.dart`.
The Flutter client uses the project's public publishable key. Never use a
Supabase secret key or the service-role key in Flutter, build arguments, or
source control.

## Authentication redirects

The Email provider must be enabled under **Authentication → Providers → Email**.

Under **Authentication → URL Configuration → Redirect URLs**, add both native
callback URLs:

- `io.hellodev.app://login-callback/`
- `io.hellodev.app://login-callback/reset-password`

For Flutter Web, add the exact origin used during local development and its
password-recovery path. For example, when Chrome runs the app at
`http://localhost:7357`, allow:

- `http://localhost:7357/`
- `http://localhost:7357/reset-password`

Use the actual port shown in the terminal; Flutter Web ports may vary. Before
a web release, add the production origin and its `/reset-password` path.
Supabase only permits redirects that match this allow-list.

The native URL scheme is registered in the Android manifest and iOS URL
configuration. The repository's `AuthRepository` sends confirmation links to
the native callback and password-reset links to the reset callback. On Web it
uses the current origin with `/` or `/reset-password`.

## Email delivery

Keep email confirmation enabled for public sign-ups. Supabase's built-in email
sender is rate-limited and is intended for development. Configure a verified
custom SMTP provider before opening registration to a wider audience. Test
confirmation and password-recovery messages on both mobile and Web before
launch.

## Database and migration history

The public developer profile is stored in `public.profiles`. The table uses
Row Level Security. Public reads are intentional so developer profiles can be
discovered; inserts and updates are limited to the authenticated profile owner.
Email addresses and passwords remain in Supabase Auth, not in the public
profile.

The migration files in `supabase/migrations/` mirror the migration history
already applied to the hosted HelloDev project. They are included so a fresh
checkout can inspect and reproduce the schema in order. These migrations have
already been applied remotely; do not reset the hosted database or re-run them
manually against the live project.

To check the local repository against the hosted migration history:

```powershell
supabase link --project-ref uokgzvzlzzcgvlpfogki
supabase migration list
```

Review the listed local and remote versions before any future database push.
Never use a database reset command against the hosted project.

## Local configuration

The project URL and public publishable key are compile-time defaults. They can
be overridden for another environment:

```powershell
flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

Only public publishable keys belong in client applications. RLS and database
grants—not secrecy of the publishable key—protect profile records.
