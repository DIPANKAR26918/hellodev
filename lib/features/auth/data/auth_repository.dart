import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_config.dart';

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
  }) {
    return _client.auth.signUp(
      email: email.trim().toLowerCase(),
      password: password,
      emailRedirectTo: _redirectUrl(recovery: false),
      data: {'display_name': displayName.trim()},
    );
  }

  Future<void> signInWithProvider(OAuthProvider provider) async {
    final isGitHub = provider == OAuthProvider.github;
    await _client.auth.signInWithOAuth(
      provider,
      redirectTo: kIsWeb
          ? '${Uri.base.origin}/auth/complete'
          : AppConfig.authCallbackUrl,
      scopes: isGitHub ? 'read:user user:email' : null,
      authScreenLaunchMode: kIsWeb
          ? LaunchMode.platformDefault
          : LaunchMode.externalApplication,
    );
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
      final path = recovery ? '/reset-password' : '/auth/complete';
      return Uri.base.origin + path;
    }
    return recovery
        ? AppConfig.authPasswordRecoveryUrl
        : AppConfig.authCallbackUrl;
  }
}
