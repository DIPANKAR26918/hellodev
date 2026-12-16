# HelloDev architecture

## Architecture goals

HelloDev follows a pragmatic feature-first architecture. The goal is to keep
product capabilities isolated, dependencies explicit, and application-wide
infrastructure small. Add domain or data layers when a feature has real
business rules or external I/O; do not create empty abstractions in advance.

## Source layout

~~~text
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
    auth/
      application/  # Auth service and dependency providers
      domain/       # Form validation rules
      presentation/ # Auth screens and auth gate
    profile/
      application/  # Profile dependency providers
      data/         # Supabase profile repository
      domain/       # Developer profile model and validation
      presentation/ # Profile, onboarding, and editing screens
    <feature>/
      presentation/
      application/
      domain/
      data/
  shared/
    widgets/       # Feature-agnostic presentation components
supabase/
  migrations/      # Versioned database schema and security changes
~~~

## Dependency direction

The application composition layer may depend on feature entry points. Features
may depend on core abstractions and shared presentation components. Core and
shared code must not import feature implementations.

Prefer dependency injection through Riverpod providers. Widgets should not
create Supabase clients or issue backend requests directly. Feature
repositories and use cases should be introduced inside the owning feature when
an actual data workflow is implemented.

## Application lifecycle

The main function performs platform binding setup and awaits
AppBootstrap.initialize() before mounting the widget tree. The bootstrap
validates Supabase configuration and initializes the client before providers
are read.

HelloDevApp reads appRouterProvider. The provider creates one router per
Riverpod container and disposes it with that container. The router observes
Supabase auth events, keeps password recovery on its dedicated route, and
protects signed-in destinations.

The root route resolves the current session and profile. New accounts and
profiles with incomplete onboarding are sent to /onboarding; completed
profiles continue to /feed.

Primary destinations use a stateful indexed shell to preserve each branch's
navigation stack. The bottom bar is used on compact layouts and a navigation
rail on wide layouts.

## Authentication and developer identity

Authentication is implemented through a feature-owned AuthService backed
by Supabase Auth. It supports email/password registration and sign-in,
confirmation resend, password reset, password update, and sign-out.

The ProfileRepository owns profile reads, username availability checks,
and profile upserts. The Supabase auth trigger creates a minimal profile row
when a new auth user is created. Onboarding updates that row rather than
attempting to create a second one.

Profile usernames are normalized to lowercase and constrained to 3–20
letters, numbers, or underscores. Display names are limited to 60 characters,
bios to 280 characters, and tech stacks to 12 distinct entries in the client.

## Backend and security boundary

Only the Supabase URL and public publishable key are accepted in the Flutter
client. Never add a Supabase secret or service-role key to the client.

The profiles table has Row Level Security enabled. Public profile reads are
intentional for future developer discovery; inserts and updates are restricted
to the signed-in user's own UUID. The profile update policy includes both
USING and WITH CHECK. Table grants are limited to the operations each
client role needs.

All public profile fields should be treated as public information. Do not add
private contact details or secrets to this table.

## Quality gates

Pull requests run:

1. Locked dependency resolution.
2. Dart formatting validation.
3. Flutter static analysis with infos treated as failures.
4. Widget, configuration, and domain validation tests.
5. Android debug APK build.
6. Web release build.

The CI build checks compile the actual platform targets, not only the Dart test
bundle. iOS builds require a macOS runner with Xcode.
