# HelloDev Rust Engine

This is the first server-side Rust engine for HelloDev. It moves authenticated social-content retrieval, feed ranking, story URL preparation, and creator search out of Dart while keeping Supabase as the source of truth.

## Current endpoints

- `GET /health` — deployment health check.
- `POST /v1/feed` — latest, following, For You, and Reels retrieval; viewer interaction state; private-media URL signing; feed ranking and delivery telemetry.
- `GET/PATCH /v1/feed/preferences` and `POST /v1/feed/feedback/{post_id}` — feed defaults and Not interested feedback.
- `GET/POST /v1/stories` and `POST /v1/stories/{story_id}/view` — active Stories, media metadata publishing, viewer state, and signed media URLs.
- `POST /v1/posts`, `GET/POST /v1/posts/{post_id}/comments`, and `POST/DELETE /v1/posts/{post_id}/{like|save|repost}` — post metadata publishing, comments, and engagement writes.
- `POST /v1/profiles/{profile_id}/follow` and `POST/DELETE /v1/topics/{topic_id}/follow` — authenticated social graph actions.
- `GET /v1/search/creators?q=...` — authenticated creator search and follow-state enrichment.

All user-scoped Supabase requests forward the user's current Supabase access token alongside the publishable key. Supabase Auth validates the token and Postgres RLS remains the authorization boundary. This service deliberately has no service-role key and no direct privileged database connection.

## Environment

Copy `.env.example` to `.env` and fill in the existing HelloDev Supabase project URL and publishable key. The service loads this local file automatically through `dotenvy`; production hosts should set the same values as protected environment variables. Never add a Supabase secret/service-role key to this service or Flutter.

Run locally from this directory:

```bash
cargo run
```

The service listens on `http://localhost:8080` by default. Set `CORS_ALLOWED_ORIGINS` to the exact browser origins that host HelloDev. Native Android/iOS requests do not use browser CORS, but the Web build does.

## Flutter rollout

The Flutter client has an opt-in Rust engine URL so the app remains usable before the service is deployed:

```bash
flutter run --dart-define=HELLODEV_ENGINE_URL=http://10.0.2.2:8080
```

Use `http://127.0.0.1:8080` for a local Flutter Web/browser session and `http://10.0.2.2:8080` for the Android emulator. A physical phone needs the computer's LAN IP. Production must use the deployed HTTPS service URL.

When `HELLODEV_ENGINE_URL` is set, the Rust service owns Home/Following/Latest/For You/Reels retrieval and ranking, Stories retrieval/publishing/view tracking, creator search, feed preferences/feedback, post metadata publishing, comments, likes/saves/reposts, follow/topic actions, viewer-state enrichment, and feed delivery telemetry. Flutter only transfers selected media files to private Supabase Storage and passes the resulting user-owned storage paths to Rust for metadata publishing. When it is empty, the existing Dart/Supabase path remains as a rollout fallback until the Rust service is deployed and verified.

## Video boundary

Rust prepares authenticated Reels/Story feeds and short-lived private Storage playback URLs. Flutter's `video_player` remains the playback adapter because Android, iOS, and Web use their native/platform media stacks; Rust is not a video decoder and should not try to replace ExoPlayer, AVPlayer, or the browser media element.

The current Supabase project stores the uploaded source files. Adaptive HLS transcoding, thumbnail generation, and a CDN-backed media worker require a separate FFmpeg worker and a deliberate storage/manifest rollout; this API does not pretend those are already configured. That is the next media-pipeline phase, not a safe change to existing published media in this PR.

## Security and operations

- Set HTTPS for any public deployment.
- Restrict `CORS_ALLOWED_ORIGINS` to the actual Web origins.
- Keep secrets in the hosting provider's environment settings, not the repository.
- Use a host with a persistent always-on service for production; a sleeping/free service will add cold-start latency to feed and playback URL requests.
- The backend never trusts a user ID supplied by the app; it resolves the authenticated user through Supabase Auth.
