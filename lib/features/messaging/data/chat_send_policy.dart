/// Keeps outgoing chat available while retaining the database-enforced
/// rule that plaintext compatibility is accepted only for conversations with
/// at least one participant who has not registered an active secure device.
Future<bool> sendWithE2eeCompatibilityFallback({
  required Future<void> Function() initializeEncryption,
  required Future<bool> Function() hasCompleteDeviceCoverage,
  required Future<void> Function() sendEncrypted,
  required Future<void> Function() sendCompatibilityPlaintext,
  required bool Function(Object error) canFallbackAfterEncryptedFailure,
}) async {
  try {
    await initializeEncryption();
  } catch (_) {
    // Secure storage or Signal initialization can fail on a device that still
    // needs to communicate with a legacy installation. PostgreSQL RLS remains
    // the final authority and rejects plaintext once every member has a device.
    await sendCompatibilityPlaintext();
    return false;
  }

  if (!await hasCompleteDeviceCoverage()) {
    await sendCompatibilityPlaintext();
    return false;
  }

  try {
    await sendEncrypted();
    return true;
  } catch (error) {
    if (!canFallbackAfterEncryptedFailure(error)) rethrow;
    await sendCompatibilityPlaintext();
    return false;
  }
}
