# HelloDev push notification setup

The Flutter client, per-user device-token table, Android notification channel and Supabase Edge Function are included in this change. Push delivery becomes active only after the Firebase and Supabase project settings below are completed. Firebase project credentials and Apple APNs credentials must stay out of Git.

## 1. Configure Firebase

1. Open Firebase Console and create or select the Firebase project for HelloDev.
2. Add an Android app with package ID `com.example.hellodev`.
3. Add an iOS app using the bundle identifier shown in Xcode under Runner > Signing & Capabilities.
4. Install the FlutterFire CLI if it is not already installed:
   ```powershell
   dart pub global activate flutterfire_cli
   ```
5. From the repository root, run:
   ```powershell
   flutterfire configure --project=<YOUR_FIREBASE_PROJECT_ID> --platforms=android,ios
   ```
   Commit the generated `lib/firebase_options.dart`, `android/app/google-services.json` and `ios/Runner/GoogleService-Info.plist` files. The checked-in `lib/firebase_options.dart` is only a harmless CI placeholder; `flutterfire configure` replaces it with your project's real app identifiers. These Firebase client configuration files are not service-account credentials. Never commit the Firebase service-account private key.
6. In Firebase Console > Project settings > Service accounts, generate a private key JSON for the server function. Store it as a Supabase secret, not in the Flutter app or repository.

## 2. Configure iOS push

In Xcode, open `ios/Runner.xcworkspace`, select the Runner target and enable **Push Notifications** plus **Background Modes > Remote notifications**. Upload an APNs authentication key in Firebase Console > Project settings > Cloud Messaging. iOS push delivery cannot be validated until the Apple Developer team and APNs key are configured.

## 3. Apply the database migration

After merging this PR, pull the latest main branch, then run:

```powershell
supabase db push --linked
```

This creates `public.device_push_tokens`. Row-level security allows each signed-in user to manage only their own registered device tokens. The service-role key is used only inside the Edge Function.

## 4. Deploy the delivery function and set secrets

Generate a random webhook secret (for example, `openssl rand -hex 32` in Git Bash) and keep the exact value private. Set both secrets:

```powershell
supabase secrets set FIREBASE_SERVICE_ACCOUNT='<PASTE_THE_COMPLETE_SERVICE_ACCOUNT_JSON>' PUSH_WEBHOOK_SECRET='<YOUR_RANDOM_WEBHOOK_SECRET>' --project-ref uokgzvzlzzcgvlpfogki
```

Deploy the Edge Function:

```powershell
supabase functions deploy send-push-notification --project-ref uokgzvzlzzcgvlpfogki
```

The function uses the project-provided `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` secrets and authenticates the database webhook using `PUSH_WEBHOOK_SECRET`.

## 5. Create the database webhook

In the Supabase Dashboard for the HelloDev project:

1. Open **Database > Webhooks** and create a webhook.
2. Name it `hellodev-push-notifications`.
3. Table: `public.notifications`; event: **INSERT**; method: **POST**.
4. URL: `https://uokgzvzlzzcgvlpfogki.supabase.co/functions/v1/send-push-notification`.
5. Add the header `x-hellodev-webhook-secret` with the same value used for `PUSH_WEBHOOK_SECRET`.
6. Save and enable the webhook.

New rows in `public.notifications` (follow, follow request, like, comment, repost and message events) will then be sent to all devices registered for the recipient. The notification tap opens the in-app Activity screen; message notifications open their conversation.

## 6. Install and test on a physical device

```powershell
flutter pub get
flutter run
```

Allow notifications when the operating system prompts. Sign in, then test from a second account: follow the first account, like/comment on a post or send a message. Verify delivery with the app in foreground, background and fully closed. Android notifications use HelloDev's branded monochrome `ic_stat_hellodev` mark in the status bar, plus the actual `ic_launcher` app artwork as the larger icon on foreground notifications.

If the user denies the OS permission, no system notification will appear until notifications are enabled from the device's app settings. Web and desktop builds do not register mobile push tokens in this implementation.
