import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'router/app_router_provider.dart';
import 'theme/app_theme.dart';

class HelloDevApp extends ConsumerWidget {
  const HelloDevApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: 'HelloDev',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      // Keep typography consistent even for widgets that do not explicitly
      // read a Material text style. The Lato font is bundled with the app.
      builder: (context, child) => DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: AppTheme.fontFamily),
        child: child ?? const SizedBox.shrink(),
      ),
      routerConfig: router,
    );
  }
}
