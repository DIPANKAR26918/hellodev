# Contributing to HelloDev

## Development workflow

1. Start from an up-to-date `main` branch.
2. Create a focused branch using `feat/`, `fix/`, or `chore/`.
3. Keep changes scoped to one logical problem.
4. Run the full quality checks before opening a pull request.
5. Open a pull request against `main`; do not push feature work directly to `main`.

## Local verification

Run from the repository root:

```powershell
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test
flutter analyze --fatal-infos
flutter test --reporter expanded
flutter build apk --debug
flutter build web --release
```

## Architecture rules

- Keep application composition, route configuration, and navigation UI in `lib/app`.
- Keep cross-cutting setup and configuration in `lib/core`.
- Keep feature-specific UI, state, business rules, and data access in that feature's directory.
- Add `application/`, `domain/`, and `data/` layers only when a real use case needs them.
- Keep shared widgets feature-agnostic.
- Inject dependencies through Riverpod providers. Do not create Supabase clients or perform backend requests inside widgets.
- Await one-time initialization before reading initialized platform services.
- Never commit credentials, Supabase secret keys, service-role keys, signing keys, or local environment files.

## Pull requests

A pull request should describe the user or engineering problem, the approach, the checks run, and any remaining risks. Include screenshots for visible UI changes and keep each PR reviewable as one coherent change.
