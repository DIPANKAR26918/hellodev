abstract final class AppConfig {
  // Publishable keys are intended for client apps. RLS is the security
  // boundary; never use a Supabase secret/service-role key in Flutter.
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://uokgzvzlzzcgvlpfogki.supabase.co',
  );
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_wmwA7eTk2B3BR255LJJm_A_gBYonztn',
  );

  /// Optional Rust API endpoint. Empty keeps the legacy path active until the
  /// Rust service has been deployed and its endpoints verified.
  static const rustEngineUrl = String.fromEnvironment(
    'HELLODEV_ENGINE_URL',
    defaultValue: '',
  );

  static const authCallbackUrl = String.fromEnvironment(
    'AUTH_CALLBACK_URL',
    defaultValue: 'io.hellodev.app://login-callback/',
  );
  static const authPasswordRecoveryUrl = String.fromEnvironment(
    'AUTH_PASSWORD_RECOVERY_URL',
    defaultValue: 'io.hellodev.app://login-callback/reset-password',
  );

  static bool get hasSupabaseConfig =>
      supabaseUrl.trim().isNotEmpty && supabasePublishableKey.trim().isNotEmpty;

  static bool get hasAnySupabaseConfig =>
      supabaseUrl.trim().isNotEmpty || supabasePublishableKey.trim().isNotEmpty;

  static void validateSupabaseConfiguration({
    required String url,
    required String publishableKey,
  }) {
    final normalizedUrl = url.trim();
    final normalizedKey = publishableKey.trim();

    if (normalizedUrl.isEmpty && normalizedKey.isEmpty) {
      return;
    }
    if (normalizedUrl.isEmpty || normalizedKey.isEmpty) {
      throw const FormatException(
        'Both SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY must be provided.',
      );
    }

    final uri = Uri.tryParse(normalizedUrl);
    if (uri == null || !uri.hasAuthority || uri.host.isEmpty) {
      throw const FormatException('SUPABASE_URL must be a valid absolute URL.');
    }

    final isLocalHost =
        uri.host == 'localhost' || uri.host == '127.0.0.1' || uri.host == '::1';
    final isSecure = uri.scheme == 'https';
    final isLocalDevelopment = uri.scheme == 'http' && isLocalHost;

    if (!isSecure && !isLocalDevelopment) {
      throw const FormatException(
        'SUPABASE_URL must use HTTPS, except for a local development URL.',
      );
    }
    if (normalizedKey.contains(RegExp(r'\s'))) {
      throw const FormatException(
        'SUPABASE_PUBLISHABLE_KEY must not contain whitespace.',
      );
    }
  }
}
