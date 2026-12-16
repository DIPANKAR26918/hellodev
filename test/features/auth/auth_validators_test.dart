import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/auth/domain/auth_validators.dart';

void main() {
  group('username validation', () {
    test('normalizes usernames to lowercase', () {
      expect(normalizeUsername('  Hello_Dev  '), 'hello_dev');
    });

    test('accepts a valid username', () {
      expect(validateUsername('hello_dev'), isNull);
    });

    test('rejects spaces and punctuation', () {
      expect(validateUsername('hello dev!'), isNotNull);
    });

    test('rejects usernames shorter than three characters', () {
      expect(validateUsername('ab'), isNotNull);
    });
  });

  group('account field validation', () {
    test('rejects malformed email addresses', () {
      expect(validateEmail('not-an-email'), isNotNull);
    });

    test('requires passwords of at least eight characters', () {
      expect(validatePassword('short'), isNotNull);
      expect(validatePassword('long-enough-password'), isNull);
    });

    test('requires a display name', () {
      expect(validateDisplayName('  '), isNotNull);
      expect(validateDisplayName('Ada Lovelace'), isNull);
    });

    test('profile links must use HTTPS', () {
      expect(validateOptionalHttpsUrl('http://example.com'), isNotNull);
      expect(validateOptionalHttpsUrl('https://example.com'), isNull);
      expect(validateOptionalHttpsUrl(''), isNull);
    });
  });
}
