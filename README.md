# HelloDev

HelloDev is a builder-first social platform for developers. It is designed
around showing real work, sharing progress, discovering projects, and finding
people to build with.

## Product direction

HelloDev is not intended to be another generic timeline. Its core content
primitives are:

- **Build logs:** small, meaningful updates about work in progress.
- **Project showcases:** a home for projects, demos, decisions, and lessons learned.
- **Technical discussions:** focused conversations around tools, engineering, and problem-solving.
- **Collaboration:** ways to discover builders and find people to work with.

The current milestone implements email/password authentication and developer
identity onboarding on top of the Flutter application foundation. Project
showcases, build logs, and the live social feed are the next product milestones.

## Technology

- Flutter 3.41.9 / Dart 3.11.5+
- Riverpod for dependency injection and application state
- GoRouter for URL-aware navigation and auth-aware route protection
- Supabase Auth and Postgres for accounts and developer profiles

## Run locally

From the repository root:

~~~powershell
flutter pub get
flutter run
~~~

To run the web target in Chrome:

~~~powershell
flutter run -d chrome
~~~

Android and web builds are checked in CI. iOS builds require macOS and Xcode.

## Supabase configuration

The repository is configured for the HelloDev Supabase project using its
public publishable key. Both values can be overridden at build time:

~~~powershell
flutter run --dart-define=SUPABASE_URL=https://uokgzvzlzzcgvlpfogki.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_your_public_key
~~~

Never place a Supabase secret or service-role key in Flutter code, build
arguments, or the repository.

See **docs/supabase-setup.md** for the required Auth redirect URL allowlist and
email-provider setup. The database schema and RLS policies are versioned under
**supabase/migrations/**.

## Project structure

- **lib/app:** app composition, route lifecycle, responsive shell, and theme
- **lib/core:** startup, configuration validation, and cross-feature providers
- **lib/features/auth:** authentication flows, service, validation, and screens
- **lib/features/profile:** developer profile model, repository, onboarding, and profile screen
- **lib/features:** product feature presentation and future application/domain/data layers
- **lib/shared:** reusable UI components with no feature-specific ownership
- **supabase/migrations:** versioned database schema and security changes

See **docs/architecture/overview.md** for the architecture rules and
**CONTRIBUTING.md** for the workflow.

## Quality checks

~~~powershell
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test
flutter analyze --fatal-infos
flutter test --reporter expanded
flutter build apk --debug
flutter build web --release
~~~
