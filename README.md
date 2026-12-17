# HelloDev

HelloDev is a builder-first social platform for developers. It is designed around showing real work, sharing progress, discovering projects, and finding people to build with.

## Product direction

HelloDev is not intended to be another generic timeline. Its core content primitives are:

- **Build logs:** small, meaningful updates about work in progress.
- **Project showcases:** a home for projects, demos, decisions, and lessons learned.
- **Technical discussions:** focused conversations around tools, engineering, and problem-solving.
- **Collaboration:** ways to discover builders and find people to work with.

## Implemented product flows

- Email/password accounts, password recovery, and persistent sessions.
- Public developer identity with a unique username, profile details, and technology stack.
- A live public feed for developer posts.
- A post composer for build logs, project showcases, technical discussions, and collaboration requests.
- Owner-only post deletion enforced by Supabase Row Level Security.

Likes, comments, follows, media uploads, direct messaging, and groups are planned as separate milestones; they are not represented by mock data.

## Technology

- Flutter 3.41.9 / Dart 3.11.5+
- Riverpod for dependency injection and application state
- GoRouter for URL-aware navigation
- Supabase Auth and Postgres with Row Level Security

## Run locally

```powershell
flutter pub get --enforce-lockfile
flutter run
```

The HelloDev Supabase project URL and its publishable key are provided as safe client configuration defaults. You can override them for another environment:

```powershell
flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

A publishable key is intentionally exposed in client applications. Never place a Supabase secret or service-role key in Flutter code, build arguments, or the repository. Database security is enforced by grants and Row Level Security, not by hiding the publishable key.

## Authentication setup

Email/password authentication is implemented. In the Supabase Dashboard:

1. Open **Authentication → Providers → Email** and ensure the Email provider is enabled.
2. Under **Authentication → URL Configuration → Redirect URLs**, add:
   - io.hellodev.app://login-callback/
   - io.hellodev.app://login-callback/reset-password
3. For a hosted web deployment, add its origin and /reset-password path as allowed redirects.
4. Configure a production SMTP provider before broad user onboarding. The built-in email sender is rate-limited.

When email confirmation is enabled, a new account must confirm its email before signing in. Password recovery opens the in-app reset screen after the user follows the email link.

## Developer identity

A profile is created automatically when a new Supabase Auth user is inserted. It stores a public username, display name, short bio, avatar URL, GitHub link, website, and tech stack. Email addresses remain in Supabase Auth and are not copied into the public profile table.

The profile table is publicly readable by design, while profile creation and updates are restricted to the authenticated owner. The RLS update policy checks ownership both before and after the update.

## Developer posts

The feed reads the latest public posts and joins only the author's public profile fields. The composer validates and publishes one of four post types, optional repository/project links, and up to eight technology labels. Authors can delete only their own posts. RLS enforces the owner boundary; client-side checks are an additional guard.

See docs/architecture/posts.md for the data model and security decisions.

## Project structure

- lib/app: app composition, route lifecycle, responsive shell, and theme
- lib/core: startup, configuration validation, and cross-feature providers
- lib/features/auth: sign in, sign up, password recovery, and auth repository
- lib/features/profile: public developer identity and profile editing
- lib/features/posts: post model, validation, persistence, and post presentation
- lib/features/feed: live feed and category filtering
- lib/features/create: post composition and publishing
- lib/shared: reusable UI components with no feature-specific ownership

See docs/architecture/overview.md and docs/architecture/authentication.md for the broader architecture and auth decisions.

## Database migrations

The migrations are versioned in timestamp order. This repository includes the profile/security changes already applied to the hosted Supabase project, along with the existing developer-post schema. The posts migration is already recorded remotely; do not apply it to that hosted project again.

## Quality checks

```powershell
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test
flutter analyze --fatal-infos
flutter test --reporter expanded
flutter build apk --debug
flutter build web --release
```

Android and web builds are checked in CI. iOS builds require macOS and Xcode.
