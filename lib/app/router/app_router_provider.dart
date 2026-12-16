import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers/supabase_client_provider.dart';
import 'app_router.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final refreshListenable = client == null
      ? null
      : _AuthStateRefreshListenable(client);
  final router = buildAppRouter(
    supabaseClient: client,
    refreshListenable: refreshListenable,
  );

  ref.onDispose(() {
    router.dispose();
    refreshListenable?.dispose();
  });
  return router;
});

class _AuthStateRefreshListenable extends ChangeNotifier {
  _AuthStateRefreshListenable(SupabaseClient client) {
    _subscription = client.auth.onAuthStateChange.listen(
      (_) => notifyListeners(),
      onError: (_) => notifyListeners(),
    );
  }

  late final StreamSubscription<AuthState> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
