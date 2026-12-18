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

## Run locally

From this directory:

```powershell
cargo run
```

The service listens on `http://localhost:8080` by default. For local Flutter development:

- Android emulator: `http://10.0.2.2:8080`.
- Physical Android phone: use the computer's LAN IP (for example, `http://192.168.1.20:8080`) and keep both devices on the same trusted Wi-Fi network. Allow the port through the computer's firewall.
- Flutter Web in the same computer's browser: `http://127.0.0.1:8080`.

Example for the Android emulator:

```powershell
flutter run --dart-define=HELLODEV_ENGINE_URL=http://10.0.2.2:8080
```

These addresses are local-development addresses, not public backend URLs. They will not work from a phone outside that local network. Café and public Wi-Fi networks can also isolate connected devices from one another.

## Deploy a public HTTPS service

The repository root contains a Render Blueprint (`render.yaml`) configured to build this Dockerfile in the Singapore region and check `/health`.

1. In Render, choose **New → Blueprint** and connect the HelloDev repository on `main`.
2. Supply `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` when prompted. Copy the existing project URL and publishable key from the app's configuration or Supabase Project Settings. Never use a Supabase secret or service-role key.
3. Deploy. Copy the HTTPS URL shown in the Render dashboard.
4. Verify that `https://YOUR_SERVICE.onrender.com/health` returns `{"ok":true,"service":"hellodev-engine"}`.
5. Build Flutter using the deployed URL:

```powershell
flutter run --dart-define=HELLODEV_ENGINE_URL=https://YOUR_SERVICE.onrender.com
flutter build apk --release --dart-define=HELLODEV_ENGINE_URL=https://YOUR_SERVICE.onrender.com
```

Install that new APK. The URL is compiled into the application, so a build that still contains `localhost`, `127.0.0.1` or `10.0.2.2` will continue to depend on the development computer.

The Blueprint selects Render Free to make a demo deployment possible without an always-on hosting commitment. Render Free services spin down after 15 minutes without inbound traffic; the first request after idle can take about a minute to wake the service. Open `/health` before showing the app. Free is for testing/hobby use and is not recommended for a production app. Use an always-on paid instance when reliability and low latency matter.

Set `CORS_ALLOWED_ORIGINS` to the exact origins serving the Flutter Web app. Native Android/iOS requests do not use browser CORS, but Web does. Keep this list narrow.

## Flutter rollout and media flow

The Flutter client has an opt-in Rust engine URL so the app remains usable before the service is deployed. If `HELLODEV_ENGINE_URL` is empty, the app uses the existing direct Dart/Supabase data path.

When configured, the Rust service owns Home/Following/Latest/For You/Reels retrieval and ranking, Stories retrieval/publishing/view tracking, creator search, feed preferences/feedback, post metadata publishing, comments, likes/saves/reposts, follow/topic actions, viewer-state enrichment, and feed delivery telemetry.

Flutter still transfers selected media files directly to private Supabase Storage and passes the resulting user-owned storage paths to Rust for metadata publishing. The Rust API is not the binary upload endpoint; the selected media must first upload successfully to Supabase Storage.

## Video boundary

Rust prepares authenticated Reels/Story feeds and short-lived private Storage playback URLs. Flutter's `video_player` remains the playback adapter because Android, iOS, and Web use their native/platform media stacks; Rust is not a video decoder and should not try to replace ExoPlayer, AVPlayer, or the browser media element.

The current Supabase project stores the uploaded source files. Adaptive HLS transcoding, thumbnail generation, and a CDN-backed media worker require a separate FFmpeg worker and a deliberate storage/manifest rollout; this API does not pretend those are already configured.

## Security and operations

- Set HTTPS for any public deployment.
- Keep secrets in the hosting provider's environment settings, not the repository.
- Restrict `CORS_ALLOWED_ORIGINS` to the actual Web origins.
- Use a host with a persistent always-on service for production; a sleeping/free service adds cold-start latency to feed and playback URL requests.
- The backend never trusts a user ID supplied by the app; it resolves the authenticated user through Supabase Auth.
