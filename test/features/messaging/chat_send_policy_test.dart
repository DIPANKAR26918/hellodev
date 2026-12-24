import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/messaging/data/chat_send_policy.dart';

void main() {
  test('falls back when Signal initialization fails on a legacy conversation', () async {
    var plaintextCalls = 0;
    final encrypted = await sendWithE2eeCompatibilityFallback(
      initializeEncryption: () async => throw StateError('secure store unavailable'),
      hasCompleteDeviceCoverage: () async => true,
      sendEncrypted: () async {},
      sendCompatibilityPlaintext: () async { plaintextCalls++; },
      canFallbackAfterEncryptedFailure: (_) => false,
    );

    expect(encrypted, isFalse);
    expect(plaintextCalls, 1);
  });

  test('uses plaintext only when device coverage is incomplete', () async {
    var plaintextCalls = 0;
    final encrypted = await sendWithE2eeCompatibilityFallback(
      initializeEncryption: () async {},
      hasCompleteDeviceCoverage: () async => false,
      sendEncrypted: () async {},
      sendCompatibilityPlaintext: () async { plaintextCalls++; },
      canFallbackAfterEncryptedFailure: (_) => false,
    );

    expect(encrypted, isFalse);
    expect(plaintextCalls, 1);
  });

  test('sends encrypted when all members have active devices', () async {
    var encryptedCalls = 0;
    var plaintextCalls = 0;
    final encrypted = await sendWithE2eeCompatibilityFallback(
      initializeEncryption: () async {},
      hasCompleteDeviceCoverage: () async => true,
      sendEncrypted: () async { encryptedCalls++; },
      sendCompatibilityPlaintext: () async { plaintextCalls++; },
      canFallbackAfterEncryptedFailure: (_) => false,
    );

    expect(encrypted, isTrue);
    expect(encryptedCalls, 1);
    expect(plaintextCalls, 0);
  });

  test('does not downgrade after an unrelated encryption failure', () async {
    var plaintextCalls = 0;
    await expectLater(
      sendWithE2eeCompatibilityFallback(
        initializeEncryption: () async {},
        hasCompleteDeviceCoverage: () async => true,
        sendEncrypted: () async => throw StateError('ciphertext write failed'),
        sendCompatibilityPlaintext: () async { plaintextCalls++; },
        canFallbackAfterEncryptedFailure: (_) => false,
      ),
      throwsA(isA<StateError>()),
    );
    expect(plaintextCalls, 0);
  });

  test('falls back for the explicit missing-device recovery case', () async {
    var plaintextCalls = 0;
    final encrypted = await sendWithE2eeCompatibilityFallback(
      initializeEncryption: () async {},
      hasCompleteDeviceCoverage: () async => true,
      sendEncrypted: () async => throw StateError('missing recipient device'),
      sendCompatibilityPlaintext: () async { plaintextCalls++; },
      canFallbackAfterEncryptedFailure: (error) =>
          error.toString().contains('missing recipient device'),
    );

    expect(encrypted, isFalse);
    expect(plaintextCalls, 1);
  });
}
