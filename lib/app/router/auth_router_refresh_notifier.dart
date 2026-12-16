import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Keeps GoRouter in sync with Supabase auth events.
///
/// A password recovery session remains active until the password is updated
/// or the user signs out. Token refreshes must not interrupt that flow.
class AuthRouterRefreshNotifier extends ChangeNotifier {
  AuthRouterRefreshNotifier(SupabaseClient client) {
    _subscription = client.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.passwordRecovery) {
        _isPasswordRecovery = true;
      } else if (state.event == AuthChangeEvent.userUpdated ||
          state.event == AuthChangeEvent.signedOut) {
        _isPasswordRecovery = false;
      }

      notifyListeners();
    });
  }

  late final StreamSubscription<AuthState> _subscription;
  bool _isPasswordRecovery = false;

  bool get isPasswordRecovery => _isPasswordRecovery;

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
