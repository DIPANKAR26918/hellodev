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
    providers/    # Cross-feature dependency providers
  features/
    <feature>/
      presentation/
      application/  # Add when orchestration/state logic warrants it
      domain/       # Add when stable business rules warrant it
      data/         # Add when remote/local persistence is introduced
  shared/
    widgets/       # Feature-agnostic presentation components
```

## Dependency direction

The application composition layer may depend on feature entry points. Features may depend on core abstractions and shared presentation components. Core and shared code must not import feature implementations.

Prefer dependency injection through Riverpod providers. Widgets should not create Supabase clients or issue backend requests directly. Feature repositories and use cases should be introduced inside the owning feature when an actual data workflow is implemented.

## Application lifecycle

`main()` performs platform binding setup and awaits `AppBootstrap.initialize()` before mounting the widget tree. The bootstrap validates optional Supabase configuration and initializes the Supabase client only when both the project URL and publishable key are supplied.

`HelloDevApp` reads `appRouterProvider`. The provider creates one router per Riverpod container and disposes it with that container. This avoids a mutable process-wide router singleton and makes route state isolated between tests and app instances.

The router is built by `buildAppRouter()`, which also accepts an initial location for focused route tests. Primary destinations use a stateful indexed shell to preserve each branch's navigation stack.

## Responsive navigation

The application shell uses a bottom navigation bar on compact layouts and a navigation rail on wide layouts. Both controls use the same destination definitions and route-branch indexes, so the responsive layout does not create duplicate navigation behavior.

## Backend and security boundary

Only `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` are accepted in the Flutter client. Production URLs must use HTTPS; plain HTTP is accepted only for local development. Never add a Supabase secret or service-role key to the client.

A publishable key does not authorize access by itself. Before real user data is exposed, enable and test Row Level Security on every exposed table and define explicit policies for storage buckets. Authentication, database schema, realtime subscriptions, and feature repositories are not yet implemented by the foundation.

## Quality gates

Pull requests run:

1. Locked dependency resolution.
2. Dart formatting validation.
3. Flutter static analysis with infos treated as failures.
4. Widget and configuration tests.
5. Android debug APK build.
6. Web release build.

The CI build checks compile the actual platform targets, not only the Dart test bundle.
