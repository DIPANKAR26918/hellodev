import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/core/config/app_config.dart';

void main() {
  group('AppConfig.validateSupabaseConfiguration', () {
    test('allows Supabase to remain unconfigured', () {
      expect(
        () => AppConfig.validateSupabaseConfiguration(
          url: '',
          publishableKey: '',
        ),
        returnsNormally,
      );
    });

    test('requires both configuration values together', () {
      expect(
        () => AppConfig.validateSupabaseConfiguration(
          url: 'https://example.supabase.co',
          publishableKey: '',
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('accepts a valid HTTPS project URL', () {
      expect(
        () => AppConfig.validateSupabaseConfiguration(
          url: 'https://example.supabase.co',
          publishableKey: 'sb_publishable_example',
        ),
        returnsNormally,
      );
    });

    test('accepts HTTP only for local development', () {
      expect(
        () => AppConfig.validateSupabaseConfiguration(
          url: 'http://127.0.0.1:54321',
          publishableKey: 'sb_publishable_example',
        ),
        returnsNormally,
      );

      expect(
        () => AppConfig.validateSupabaseConfiguration(
          url: 'http://example.supabase.co',
          publishableKey: 'sb_publishable_example',
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects malformed URLs, whitespace, and secret keys', () {
      expect(
        () => AppConfig.validateSupabaseConfiguration(
          url: 'not-a-url',
          publishableKey: 'sb_publishable_example',
        ),
        throwsA(isA<FormatException>()),
      );

      expect(
        () => AppConfig.validateSupabaseConfiguration(
          url: 'https://example.supabase.co',
          publishableKey: 'sb_publishable example',
        ),
        throwsA(isA<FormatException>()),
      );

      expect(
        () => AppConfig.validateSupabaseConfiguration(
          url: 'https://example.supabase.co',
          publishableKey: 'sb_secret_never_use_this_in_a_client',
        ),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
