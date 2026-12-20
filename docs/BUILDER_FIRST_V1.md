# Builder-first experience v1

HelloDev is evolving from a developer-content feed into a social network where developers can find collaborators, unblock work, learn by building, and earn recognition for useful contributions.

## Product surfaces

- **Home** remains the social stream. Stories, posts, and Reels continue to work, with a small entry point into the Builder Space.
- **Build** is the new primary destination for collaboration. It contains Projects, Help desk, Missions, People, and Ranks.
- **Projects** are public-by-default build spaces with a summary, status, tech stack, requested roles, a team, join requests, and a shared task board.
- **Help desk** supports technical questions, reproducible debugging requests, and code reviews. Developers can post written explanations, code snippets, and repository references. The request author can accept one response as the solution.
- **Missions** are structured community challenges. Developers submit an explanation plus optional repository and demo links. The first seeded mission is a weather app build.
- **People** keeps developer search and suggested accounts available from the Builder Space. The existing topic-discovery screen remains available at `/explore/topics`.
- **Ranks** shows contribution earned through accepted solutions, project collaboration, and mission submissions.

Projects also include a build log for progress, milestones, releases and blockers; a member-only team discussion; and a shared resource library for design, documentation, API, repository and demo links.

## Contribution model

Contribution points are intentionally based on actions with a verifiable outcome:

| Event | Points |
| --- | ---: |
| A help response is accepted by the request author | 25 |
| A developer is accepted into a project team | 10 |
| A developer submits a mission | 5 |

Points are recorded by database triggers in `builder_contribution_events`. Clients cannot insert or edit this ledger directly. A unique source/event constraint prevents duplicate points for the same source action. The leaderboard includes public profiles only.

These points are a lightweight recognition mechanism, not a measure of engineering skill or a hiring credential.

## Database and access control

Apply the migrations in chronological order:

1. `20261220120000_builder_workspace_core.sql`
2. `20261220123000_builder_join_request_reapply.sql`
3. `20261220130000_project_activity_resources.sql`

The new tables use Row Level Security. Project owners control project metadata and review join requests. Project members can read and manage shared tasks, publish build updates, join team discussions, and share resources. Public project viewers can read the public build log, discussion and resources. Help request authors own their requests and alone can accept a solution. Mission content is read-only to clients; submissions are limited to one per developer per mission. Reputation writes happen only inside database triggers.

The application expects the existing `profiles`, `auth.users`, and standard Supabase Auth setup to be present. No auth table, sign-in provider, callback URL, or onboarding flow is replaced by this feature.

## Rollout notes

- Apply both migrations to the intended Supabase project before testing Build features on a real account.
- The client uses the existing Supabase connection and authenticated session; no service-role key belongs in the Flutter app.
- The first mission is seeded with a 14-day deadline from migration application time. Future missions should be created by a trusted operator workflow.
- Validate RLS with at least two signed-in test users: project owner vs non-member, requester vs response author, and public vs private profile.
- Home, Stories, Reels, creator uploads, Inbox, notifications, profile editing, OAuth, email verification, password recovery, and onboarding remain on their existing routes and repositories.
