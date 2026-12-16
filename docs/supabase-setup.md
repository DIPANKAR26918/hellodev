# Supabase setup for HelloDev

HelloDev uses the Supabase project configured in
**lib/core/config/app_config.dart**. The Flutter app uses only the project's
public publishable key. Never add a secret key or the service-role key to
client code, build arguments, or Git.

## Database

The profile schema is versioned in **supabase/migrations/**. The migrations in
this repository match the profile schema and security changes already applied
to the hosted HelloDev project.

The **profiles** table stores public developer identity fields. Row Level
Security is enabled. Profile reads are public so developers can eventually
discover each other; inserts and updates are restricted to the authenticated
user whose UUID matches the row ID. The account creation trigger creates an
incomplete profile row, and the onboarding flow updates that row after the
developer selects a username.

When linking a fresh local checkout to the hosted project, use the Supabase CLI
and inspect the migration list before pushing:

~~~powershell
supabase link --project-ref uokgzvzlzzcgvlpfogki
supabase migration list
~~~

Do not reset the hosted database to apply these migrations. They have already
been applied to the hosted project.

## Authentication redirect URLs

Open [HelloDev Auth URL Configuration](https://supabase.com/dashboard/project/uokgzvzlzzcgvlpfogki/auth/url-configuration).

Under **Authentication → URL Configuration → Additional Redirect URLs**, add:

- hellodev://auth-callback/ for Android and iOS.
- The exact local web origin printed by flutter run -d chrome, such as
  http://localhost:7357.
- The production web origin when a web deployment exists.

Supabase only redirects to URLs permitted by this allowlist. If a confirmation
or password-reset link opens a browser error instead of returning to HelloDev,
check these entries first.

The app uses the browser's current origin for web redirects and
hellodev://auth-callback/ for mobile redirects. Override the mobile redirect
at build time only when the registered scheme changes:

~~~powershell
flutter run --dart-define=HELLODEV_AUTH_REDIRECT=hellodev://auth-callback/
~~~

## Email provider

Keep the Email provider enabled. During development, Supabase's default email
service may be sufficient for a small number of test messages. Configure a
custom SMTP provider before a public launch so confirmation and reset emails
are delivered reliably and within your provider's limits.

Email confirmation is handled by the app: new users see a verification
instruction screen, can request another confirmation message, and are sent to
profile onboarding after confirming and signing in.

## Local app configuration

The supplied project's URL and publishable key are the compile-time defaults.
You can override them without editing source code:

~~~powershell
flutter run --dart-define=SUPABASE_URL=https://uokgzvzlzzcgvlpfogki.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_your_public_key
~~~

Only publishable keys are suitable for Flutter client code. The database
policies—not secrecy of the publishable key—protect user data.
