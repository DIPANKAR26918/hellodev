import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/notifications/push_notification_service.dart';
import '../features/messaging/application/messaging_providers.dart';

import 'router/app_router_provider.dart';
import 'theme/app_theme.dart';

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
      themeMode: ThemeMode.system,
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
