# HelloDev

HelloDev is a social platform for developers to share the work behind what they build: project updates, short demos, code walkthroughs, learning moments and conversations with other builders.

## Product experience

- **Home:** the default signed-in destination, with a circular Stories rail, For You / Following feeds, a Reels spotlight and the developer update stream.
- **Stories:** image or video updates that leave the active story rail after 24 hours, with a full-screen viewer and viewed state.
- **Reels:** full-screen vertical video playback with real like, comment, repost, save and follow actions.
- **Posts:** text or multi-image updates with project context and public engagement.
- **Explore:** search creator accounts and follow public or private profiles.
- **Create:** one composer for posts, reels and stories.
- **Inbox:** direct and group conversations, creator search, realtime text messages and unread state.
- **Activity:** notifications for follow requests, follows, likes, comments, reposts and new messages.

The interaction model takes useful ideas from social products and adapts them to developer content. It does not copy another product's branding or claim to implement every feature of Instagram.

## Technology

- Flutter 3.41.9 / Dart 3.11.5+
- Riverpod and GoRouter
- Supabase Auth, Postgres, Row Level Security, Realtime and private Storage
- Lato bundled locally for consistent typography
- image_picker for local media selection
- video_player for feed, stories and reels playback
- tusc for resumable uploads for larger media

## Run locally

```powershell
flutter pub get
flutter run
```

The HelloDev Supabase URL and publishable key are client configuration values. Override them for another environment with:

```powershell
flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

Never place a Supabase secret or service-role key in Flutter code, build arguments, or the repository. Database security is enforced by grants and Row Level Security.

## Authentication

Email/password sign-in, sign-up, password recovery, persistent sessions and the signed-in redirect to Home are implemented. Add these callback URLs in Supabase Authentication → URL Configuration:

- `io.hellodev.app://login-callback/`
- `io.hellodev.app://login-callback/reset-password`

Configure a production SMTP provider before broad onboarding. Supabase's built-in email sender is rate-limited.

## Social data and security

The social migrations introduce follows (including private-account requests), media metadata, likes, comments, saves, reposts, 24-hour stories, story views, blocks, content reports, conversations, group membership, messages and activity notifications.

All exposed social tables use Row Level Security. Post and story visibility checks account privacy, accepted follows and blocks. Likes, comments and reposts inherit post visibility. Saves and story-view history are private to the account. Conversations and messages require membership. Notifications are visible only to their recipient. Media is stored in a private bucket and clients use short-lived signed viewing URLs.

The migrations are versioned in `supabase/migrations`. They must be reviewed and applied to the connected Supabase project before the new social screens can read/write their schema. They are intentionally not applied automatically by CI.

## Current scope and next milestones

The first social slice covers Home, story publishing/viewing, post/reel publishing, vertical Reels, feed engagement, creator search, public/private follow requests, direct/group text messaging, activity notifications and basic block/report controls.

Media/file attachments in chat, delivery receipts, typing presence, message reactions, full group administration, notification push delivery, report-review tooling, creator analytics, full video editing and advanced personalized ranking still need dedicated work before they should be represented as live features. The initial feed uses transparent query ordering rather than pretending an ML recommendation system exists.

## Quality checks

```powershell
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze --fatal-infos
flutter test --reporter expanded
flutter build apk --debug
flutter build web --release
```

Android and Web builds run in CI. iOS builds require macOS and Xcode.
