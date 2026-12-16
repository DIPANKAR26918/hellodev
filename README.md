# HelloDev

HelloDev is a builder-first social platform for developers. It is designed around showing real work, sharing progress, discovering projects, and finding people to build with.

## Product direction

HelloDev is not intended to be another generic timeline. Its core content primitives are:

- **Build logs:** small, meaningful updates about work in progress.
- **Project showcases:** a home for projects, demos, decisions, and lessons learned.
- **Technical discussions:** focused conversations around tools, engineering, and problem-solving.
- **Collaboration:** ways to discover builders and find people to work with.

The repository currently contains the Flutter application foundation. Authentication and production product workflows are intentionally not represented by fake data.

## Technology

- Flutter 3.41.9 / Dart 3.11.5+
- Riverpod for dependency injection and application state
- GoRouter for URL-aware navigation
- Supabase Flutter for the planned backend integration

## Run locally

From the repository root:

```powershell
flutter pub get
flutter run
```

To run the web target in Chrome:

```powershell
flutter run -d chrome
```

Android and web builds are checked in CI. iOS builds require macOS and Xcode.

## Optional Supabase configuration

The app starts without Supabase configured. To enable the client bootstrap, pass your project URL and **publishable** key at build time:

```powershell
flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

Production project URLs must use HTTPS. HTTP is allowed only for a local development endpoint. Only a publishable key belongs in a client application. Never place a Supabase secret or service-role key in Flutter code, build arguments, or the repository.

Before exposing real user data, configure and verify Row Level Security policies for every exposed table and storage bucket.

## Project structure

- `lib/app`: app composition, route lifecycle, responsive shell, and theme
- `lib/core`: startup, configuration validation, and cross-feature providers
- `lib/features`: feature-owned presentation and future application/domain/data layers
- `lib/shared`: reusable UI components with no feature-specific ownership
- `docs/architecture`: dependency direction and architectural decisions

See [docs/architecture/overview.md](docs/architecture/overview.md) for the architecture rules and [CONTRIBUTING.md](CONTRIBUTING.md) for the workflow.

## Quality checks

```powershell
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test
flutter analyze --fatal-infos
flutter test --reporter expanded
flutter build apk --debug
flutter build web --release
```
