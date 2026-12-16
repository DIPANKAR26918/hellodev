# Architecture overview

## Architectural intent

HelloDev uses a feature-first Flutter structure. The foundation separates application composition, cross-cutting infrastructure, feature-owned code, and reusable UI so product work can grow without turning the repository into a collection of unrelated screens.

## Top-level structure

- `app/` composes the application, routing, navigation shell, and design theme.
- `core/` contains configuration, startup/bootstrap work, and cross-feature infrastructure providers.
- `features/` owns product capabilities. Each feature can grow into `presentation/`, `application/`, `domain/`, and `data/` layers as its complexity requires.
- `shared/` contains reusable components that do not belong to one feature.
- `docs/` records architecture and engineering decisions.

## Dependency direction

The intended dependency direction is:

`app -> features -> core/shared`

Feature modules may use shared UI and core abstractions. Core must not import feature code. Shared widgets must remain feature-agnostic. Avoid creating abstractions before a real use case requires them.

## State and navigation

Riverpod is the application dependency/state-management layer. GoRouter owns URL-aware navigation. The bottom navigation uses a stateful indexed shell so switching between primary destinations preserves each branch's navigation state.

## Backend boundary

Supabase initialization is optional at startup. The app reads only compile-time `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` values. Feature UI must not call Supabase directly; introduce feature-owned repositories and providers when a real feature needs remote data.

A publishable key is not an authorization boundary. Before real user data is exposed, enable Row Level Security on every exposed table and define policies that express ownership and the intended access model. Storage buckets also need explicit access policies. Never place a Supabase secret or service-role key in this client repository.

## Current scope

The current foundation provides startup composition, light/dark themes, five primary navigation destinations, optional Supabase client access, baseline tests, and CI. Authentication, data models, post creation, feeds, messaging, and profile workflows are intentionally not simulated with fake data; they should be implemented as separate product slices.
