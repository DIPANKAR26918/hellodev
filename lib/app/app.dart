import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/notifications/push_notification_service.dart';
import '../features/messaging/application/messaging_providers.dart';

import 'router/app_router_provider.dart';
import 'theme/app_theme.dart';

class _HelloDevScrollBehavior extends MaterialScrollBehavior {
  const _HelloDevScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    ...super.dragDevices,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
  };
}

class HelloDevApp extends ConsumerWidget {
  const HelloDevApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(signalDeviceRegistrationProvider);
    final router = ref.watch(appRouterProvider);
    PushNotificationService.attachRouter(router);

    return MaterialApp.router(
      title: 'HelloDev',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      // The browser experience has one consistent light appearance. Native
      // Android and iOS builds continue to follow the device appearance.
      themeMode: kIsWeb ? ThemeMode.light : ThemeMode.system,
      scrollBehavior: const _HelloDevScrollBehavior(),
      // Keep typography consistent even for widgets that do not explicitly
      // read a Material text style. The Lato font is bundled with the app.
      builder: (context, child) {
        final theme = Theme.of(context);
        return CupertinoTheme(
          data: CupertinoThemeData(
            brightness: theme.brightness,
            primaryColor: theme.colorScheme.primary,
            textTheme: CupertinoTextThemeData(
              textStyle: TextStyle(
                fontFamily: AppTheme.fontFamily,
                color: theme.colorScheme.onSurface,
              ),
              actionTextStyle: TextStyle(
                fontFamily: AppTheme.fontFamily,
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          child: DefaultTextStyle.merge(
            style: const TextStyle(fontFamily: AppTheme.fontFamily),
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      routerConfig: router,
    );
  }
}
