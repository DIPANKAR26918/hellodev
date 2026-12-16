import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/auth/domain/auth_validation.dart';

void main() {
  group('AuthValidation', () {
    test('accepts a valid email and rejects malformed addresses', () {
      expect(AuthValidation.emailError('dev@example.com'), isNull);
      expect(AuthValidation.emailError('not-an-email'), isNotNull);
      expect(AuthValidation.emailError('  '), isNotNull);
    });

    test('requires passwords to contain at least eight characters', () {
      expect(AuthValidation.passwordError('longpass1'), isNull);
      expect(AuthValidation.passwordError('short'), isNotNull);
    });

    test('checks matching password confirmation', () {
      expect(
        AuthValidation.confirmPasswordError('longpass1', 'longpass1'),
        isNull,
      );
      expect(
        AuthValidation.confirmPasswordError('different1', 'longpass1'),
        isNotNull,
      );
    });

    test('validates display names', () {
      expect(AuthValidation.displayNameError('Dip'), isNull);
      expect(AuthValidation.displayNameError(' '), isNotNull);
    });
  });
}
