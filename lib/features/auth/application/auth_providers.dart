import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/providers/supabase_client_provider.dart';
import '../data/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : AuthRepository(client);
});

final authRouteStateProvider = Provider<AuthRouteState>((ref) {
  final state = AuthRouteState();
  ref.onDispose(state.dispose);
  return state;
});

/// Small in-memory routing cache for the required first-run onboarding flow.
/// The database remains the source of truth; this only avoids a profile query
/// on every in-app navigation.
class AuthRouteState extends ChangeNotifier {
  String? _cachedUserId;
  bool? _onboardingCompleted;
  String? _pendingEmailVerificationUserId;

  Future<bool> isOnboardingCompleted(
    SupabaseClient client,
    String userId,
  ) async {
    if (_cachedUserId != userId) {
      _cachedUserId = userId;
      _onboardingCompleted = null;
    }

    final cached = _onboardingCompleted;
    if (cached != null) return cached;

    final row = await client
        .from('profiles')
        .select('onboarding_completed')
        .eq('id', userId)
        .maybeSingle();
    final completed = row?['onboarding_completed'] as bool? ?? false;
    _onboardingCompleted = completed;
    notifyListeners();
    return completed;
  }

  void markEmailVerificationPending(String userId) {
    _pendingEmailVerificationUserId = userId;
  }

  bool consumeEmailVerificationReturn(String userId) {
    if (_pendingEmailVerificationUserId != userId) return false;
    _pendingEmailVerificationUserId = null;
    return true;
  }

  void markOnboardingCompleted(String userId) {
    _cachedUserId = userId;
    _onboardingCompleted = true;
    notifyListeners();
  }

  void onAuthStateChanged(String? userId) {
    if (_cachedUserId == userId) return;
    _cachedUserId = userId;
    _onboardingCompleted = null;
    if (userId == null) {
      _pendingEmailVerificationUserId = null;
    }
    notifyListeners();
  }

  @visibleForTesting
  void reset() {
    _cachedUserId = null;
    _onboardingCompleted = null;
    _pendingEmailVerificationUserId = null;
    notifyListeners();
  }
}
