import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import '../domain/auth_validators.dart';

class UsernameAlreadyTakenException implements Exception {
  const UsernameAlreadyTakenException();
}

class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) {
    return _client.auth.signInWithPassword(
      email: email.trim().toLowerCase(),
      password: password,
    );
  }

  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String displayName,
    required String username,
  }) async {
    final normalizedUsername = normalizeUsername(username);
    final existing = await _client
        .from('profiles')
        .select('id')
        .eq('username', normalizedUsername)
        .maybeSingle();

    if (existing != null) {
      throw const UsernameAlreadyTakenException();
    }

    try {
      return await _client.auth.signUp(
        email: email.trim().toLowerCase(),
        password: password,
        emailRedirectTo: _redirectUrl(recovery: false),
        data: {
          'display_name': displayName.trim(),
          'username': normalizedUsername,
        },
      );
    } on AuthException catch (error) {
      final message = error.message.toLowerCase();
      if (message.contains('profiles_username_key') ||
          message.contains('duplicate key') ||
          message.contains('username')) {
        throw const UsernameAlreadyTakenException();
      }
      rethrow;
    }
  }

  Future<void> sendPasswordReset(String email) {
    return _client.auth.resetPasswordForEmail(
      email.trim().toLowerCase(),
      redirectTo: _redirectUrl(recovery: true),
    );
  }

  Future<void> updatePassword(String password) async {
    await _client.auth.updateUser(UserAttributes(password: password));
  }

  Future<void> signOut() => _client.auth.signOut();

  String _redirectUrl({required bool recovery}) {
    if (kIsWeb) {
      final path = recovery ? '/reset-password' : '/';
      return Uri.base.origin + path;
    }
    return recovery
        ? AppConfig.authPasswordRecoveryUrl
        : AppConfig.authCallbackUrl;
  }
}
