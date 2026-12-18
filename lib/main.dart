import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'app/app.dart';
import 'core/bootstrap/app_bootstrap.dart';
import 'features/social/data/reel_video_cache.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    usePathUrlStrategy();
  }
  await ReelVideoCache.initialize();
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
}
