import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers/supabase_client_provider.dart';
import '../../features/auth/application/auth_providers.dart';
import 'app_router.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final authRouteState = ref.watch(authRouteStateProvider);
  final refreshListenable = client == null
      ? null
      : _AuthStateRefreshListenable(client, authRouteState);
  final router = buildAppRouter(
    supabaseClient: client,
    authRouteState: authRouteState,
    refreshListenable: refreshListenable,
  );

  ref.onDispose(() {
    router.dispose();
    refreshListenable?.dispose();
  });
  return router;
});

class _AuthStateRefreshListenable extends ChangeNotifier {
  _AuthStateRefreshListenable(SupabaseClient client, AuthRouteState routeState)
    : _routeState = routeState {
    _routeState.addListener(_notifyRouter);
    _subscription = client.auth.onAuthStateChange.listen(
      (state) => _routeState.onAuthStateChanged(state.session?.user.id),
      onError: (_) => notifyListeners(),
    );
  }

  final AuthRouteState _routeState;
  late final StreamSubscription<AuthState> _subscription;

  void _notifyRouter() => notifyListeners();

  @override
  void dispose() {
    _subscription.cancel();
    _routeState.removeListener(_notifyRouter);
    super.dispose();
  }
}
