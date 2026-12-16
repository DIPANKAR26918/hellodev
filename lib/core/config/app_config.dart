abstract final class AppConfig {
  // This is a public publishable key intended for client applications.
  // Never place an sb_secret_ or service_role key in a Flutter client.
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://uokgzvzlzzcgvlpfogki.supabase.co',
  );
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_wmwA7eTk2B3BR255LJJm_A_gBYonztn',
  );
  static const authRedirectUrl = String.fromEnvironment(
    'HELLODEV_AUTH_REDIRECT',
    defaultValue: 'hellodev://auth-callback/',
  );

  static bool get hasSupabaseConfig =>
      supabaseUrl.trim().isNotEmpty &&
      supabasePublishableKey.trim().isNotEmpty;

  static bool get hasAnySupabaseConfig =>
      supabaseUrl.trim().isNotEmpty ||
      supabasePublishableKey.trim().isNotEmpty;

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

    if (normalizedKey.startsWith('sb_secret_') ||
        normalizedKey == 'service_role') {
      throw const FormatException(
        'A Supabase secret or service-role key must never be used in the client.',
      );
    }
  }
}
