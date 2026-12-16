# Contributing to HelloDev

## Development workflow

1. Start from an up-to-date `main` branch.
2. Create a focused branch using a prefix such as `feat/`, `fix/`, or `chore/`.
3. Keep changes scoped to one logical piece of work.
4. Format, analyze, and test before opening a pull request.
5. Open a pull request against `main`; do not push feature work directly to `main`.

## Local checks

Run from the repository root:

```powershell
flutter pub get
dart format lib test
flutter analyze --fatal-infos
flutter test --reporter expanded
```

## Architecture rules

- Keep app-wide composition and navigation in `lib/app`.
- Keep cross-cutting configuration and bootstrap code in `lib/core`.
- Keep feature-specific UI, state, domain logic, and data access inside that feature's directory.
- Shared widgets must remain feature-agnostic.
- UI widgets should not make Supabase calls directly. Route data access through feature-owned repositories/providers.
- Never commit credentials, Supabase secret keys, service-role keys, signing keys, or local environment files.

## Pull requests

A pull request should explain the user or engineering problem, the approach taken, relevant tests, and any follow-up work. Keep the PR small enough to review as a coherent change.
