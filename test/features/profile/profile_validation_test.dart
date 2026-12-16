import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/profile/domain/profile_validation.dart';

void main() {
  group('ProfileValidation', () {
    test('normalizes usernames and accepts supported characters', () {
      expect(ProfileValidation.normalizeUsername('  Dip_Dev  '), 'dip_dev');
      expect(ProfileValidation.usernameError('Dip_Dev'), isNull);
    });

    test('rejects usernames outside the database constraint', () {
      expect(ProfileValidation.usernameError('ab'), isNotNull);
      expect(ProfileValidation.usernameError('bad name'), isNotNull);
      expect(
        ProfileValidation.usernameError('username-that-is-too-long-123'),
        isNotNull,
      );
    });

    test('normalizes URLs and rejects non-web protocols', () {
      expect(
        ProfileValidation.normalizeOptionalUrl('github.com/dip'),
        'https://github.com/dip',
      );
      expect(ProfileValidation.urlError('ftp://example.com'), isNotNull);
      expect(ProfileValidation.urlError(''), isNull);
    });

    test('deduplicates technology tags', () {
      expect(
        ProfileValidation.parseTechStack('Flutter, Dart, flutter, Supabase'),
        ['Flutter', 'Dart', 'Supabase'],
      );
      expect(ProfileValidation.parseTechStack(' , , '), isEmpty);
    });
  });
}
