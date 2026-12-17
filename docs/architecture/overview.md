# HelloDev architecture

## Architecture goals

HelloDev follows a pragmatic feature-first architecture. The goal is to keep product capabilities isolated, dependencies explicit, and application-wide infrastructure small. Add domain or data layers when a feature has real business rules or external I/O; do not create empty abstractions in advance.

## Source layout

```text
lib/
  app/
    router/       # Route definitions, router lifecycle, and route-level errors
    shell/        # Responsive application navigation
    theme/        # Design tokens and Material themes
  core/
    bootstrap/    # One-time startup initialization
    config/       # Compile-time configuration and validation
    providers/    # Cross-feature infrastructure providers
  features/
    auth/
      application/  # Auth providers
      data/         # Supabase Auth repository
      domain/       # Input validation and auth rules
      presentation/ # Auth screens
    profile/
      application/  # Profile providers
      data/         # Supabase profile repository
      domain/       # Developer profile model
      presentation/ # Public profile and profile editing
    posts/
      application/  # Feed and repository providers
      data/         # Supabase post repository
      domain/       # Post types, model, and validation rules
      presentation/ # Reusable post cards
    feed/
      presentation/ # Public feed and category filters
    create/
      presentation/ # Post composition and publishing
    <feature>/
      presentation/
      application/  # Add when orchestration/state logic warrants it
      domain/       # Add when stable business rules warrant it
      data/         # Add when remote/local persistence is introduced
  shared/
    widgets/       # Feature-agnostic components
supabase/
  migrations/      # Versioned SQL schema changes
```

## Dependency direction

The application composition layer may depend on feature entry points. Features may depend on core abstractions and shared presentation components. Core and shared code must not import feature implementations.

Prefer dependency injection through Riverpod providers. Widgets should not create Supabase clients or issue database requests directly. Feature repositories own remote requests and data mapping.

## Application lifecycle

The app entry point performs platform binding setup, configures path-based web URLs, and awaits bootstrap initialization before mounting the widget tree. The bootstrap validates the project URL and publishable key, then initializes Supabase once.

The app router is scoped to the Riverpod container and is disposed with that container. When Supabase is configured, an auth-state listenable refreshes GoRouter after session changes. Unauthenticated users are redirected to sign in; authenticated users cannot return to the sign-in or registration screens.

Primary destinations use a stateful indexed shell to preserve each branch's navigation stack.

## Backend and security boundary

Only the Supabase project URL and publishable key are accepted in the Flutter client. Production URLs must use HTTPS. Never add a Supabase secret or service-role key to the client.

The profiles table contains public developer identity only. It has Row Level Security enabled. Public reads are intentional; inserts and updates require auth.uid() = id, and updates repeat the ownership condition in both USING and WITH CHECK. Email addresses remain in Supabase Auth and are not copied into the public profile table.

The posts table has RLS enabled. Public reads return developer content and the related public profile fields. Insert, update, and delete policies require the authenticated user to own the post. The feed query explicitly selects only public author identity fields; it never requests email or auth metadata.

## Quality gates

Pull requests run locked dependency resolution, formatting, static analysis, tests, an Android debug build, and a web release build. CI compiles the platform targets, not only the Dart test bundle.
