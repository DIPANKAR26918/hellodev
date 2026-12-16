import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/supabase_client_provider.dart';
import 'app_router.dart';
import 'app_routes.dart';
import 'auth_router_refresh_notifier.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final authRefreshNotifier = client == null
      ? null
      : AuthRouterRefreshNotifier(client);

  if (authRefreshNotifier != null) {
    ref.onDispose(authRefreshNotifier.dispose);
  }

  final router = buildAppRouter(
    supabaseClient: client,
    authRefreshNotifier: authRefreshNotifier,
    initialLocation: client == null ? AppRoutes.feed : AppRoutes.entry,
  );

  ref.onDispose(router.dispose);
  return router;
});
