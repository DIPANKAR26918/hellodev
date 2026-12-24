import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'core/bootstrap/app_bootstrap.dart';
import 'core/config/app_config.dart';
import 'core/notifications/push_notification_service.dart';
import 'features/social/data/reel_video_cache.dart';
import 'features/messaging/data/e2ee/signal_e2ee_client.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    usePathUrlStrategy();
  }
  await LiveKitClient.initialize();
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS)) {
    await MobileAds.instance.initialize();
  }
  await ReelVideoCache.initialize();
  await SignalE2eeClient.clearTemporaryDecryptedMedia();
  await AppBootstrap.initialize();

  runApp(
    ProviderScope(
      retry: (retryCount, error) {
        if (retryCount >= 2) return null;
        return Duration(milliseconds: 300 * (1 << retryCount));
      },
      child: const HelloDevApp(),
    ),
  );

  if (AppConfig.hasSupabaseConfig) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        PushNotificationService.initialize(Supabase.instance.client),
      );
    });
  }
}
