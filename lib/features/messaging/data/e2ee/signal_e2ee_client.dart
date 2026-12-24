import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:libsignal/libsignal.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:synchronized/synchronized.dart';

import 'secure_signal_store.dart';

class E2eeDeviceRegistration {
  const E2eeDeviceRegistration({
    required this.deviceId,
    required this.protocolDeviceId,
    required this.installationId,
  });

  final String deviceId;
  final int protocolDeviceId;
  final String installationId;
}

class EncryptedDeviceEnvelope {
  const EncryptedDeviceEnvelope({
    required this.recipientDeviceId,
    required this.messageType,
    required this.ciphertext,
  });

  final String recipientDeviceId;
  final int messageType;
  final String ciphertext;

  Map<String, dynamic> toMap() => {
    'recipient_device_id': recipientDeviceId,
    'message_type': messageType,
    'ciphertext': ciphertext,
  };
}

/// Signal Protocol client for one authenticated HelloDev installation.
///
/// This owns only the current device's private identity, pre-keys and ratchet
/// state. Supabase receives public pre-keys and per-device ciphertext envelopes.
class SignalE2eeClient {
  SignalE2eeClient._({
    required SupabaseClient supabase,
    required String accountId,
    required SecureSignalStore secureStore,
    required E2eeDeviceRegistration deviceRegistration,
  }) : _supabase = supabase,
       userId = accountId,
       store = secureStore,
       registration = deviceRegistration {
    localAddress = ProtocolAddress(
      name: userId,
      deviceId: registration.protocolDeviceId,
    );
  }

  final SupabaseClient _supabase;
  final String userId;
  final SecureSignalStore store;
  final E2eeDeviceRegistration registration;
  late final ProtocolAddress localAddress;

  final Map<String, Lock> _addressLocks = {};

  static final Map<String, Future<SignalE2eeClient>> _instances = {};

  static Future<SignalE2eeClient> open(SupabaseClient supabase) {
    final currentUser = supabase.auth.currentUser;
    if (currentUser == null) {
      throw const AuthException('Sign in to enable encrypted messaging.');
    }
    final existing = _instances[currentUser.id];
    if (existing != null) return existing;

    late final Future<SignalE2eeClient> pending;
    pending = _open(supabase, currentUser.id).catchError((
      Object error,
      StackTrace stackTrace,
    ) {
      _instances.remove(currentUser.id);
      Error.throwWithStackTrace(error, stackTrace);
    });
    _instances[currentUser.id] = pending;
    return pending;
  }

  static Future<SignalE2eeClient> _open(
    SupabaseClient supabase,
    String userId,
  ) async {
    if (kIsWeb) {
      throw UnsupportedError(
        'End-to-end encrypted sending is currently supported on Android and iOS only.',
      );
    }
    await LibSignal.init();
    final store = await SecureSignalStore.open(userId);
    try {
    await _ensureReceivingPreKeys(store);

    final identity = await store.getIdentityKeyPair();
    final signedPreKeyId = (await store.getAllSignedPreKeyIds()).reduce(
      (a, b) => a > b ? a : b,
    );
    final signedPreKey = await store.loadSignedPreKey(signedPreKeyId);
    if (signedPreKey == null) {
      throw StateError('The local signed pre-key is missing.');
    }

    final preKeyIds = await store.getAllPreKeyIds();
    final kyberIds = await store.getAllKyberPreKeyIds();

    final registrationResult = await supabase.rpc<Map<String, dynamic>>(
      'register_messaging_device',
      params: {
        'p_installation_id': store.installationId,
        'p_registration_id': await store.getLocalRegistrationId(),
        'p_identity_public_key': base64Encode(identity.publicKey),
        'p_signed_pre_key_id': signedPreKey.id(),
        'p_signed_pre_key_public': base64Encode(signedPreKey.publicKey()),
        'p_signed_pre_key_signature': base64Encode(signedPreKey.signature()),
        'p_one_time_pre_keys': [
          for (final id in preKeyIds)
            if (await store.loadPreKey(id) case final record?)
              {
                'key_id': id,
                'public_key': base64Encode(record.publicKey()),
              },
        ],
        'p_kyber_pre_keys': [
          for (final id in kyberIds)
            if (await store.loadKyberPreKey(id) case final record?)
              {
                'key_id': id,
                'public_key': base64Encode(record.getPublicKey().serialize()),
                'signature': base64Encode(record.signature()),
              },
        ],
      },
    );

    final deviceId = registrationResult['device_id'] as String?;
    final protocolDeviceId = registrationResult['protocol_device_id'] as int?;
    if (deviceId == null ||
        protocolDeviceId == null ||
        protocolDeviceId < 1 ||
        protocolDeviceId > 127) {
      throw StateError('Supabase returned an invalid messaging device.');
    }

    return SignalE2eeClient._(
      supabase: supabase,
      accountId: userId,
      secureStore: store,
      deviceRegistration: E2eeDeviceRegistration(
        deviceId: deviceId,
        protocolDeviceId: protocolDeviceId,
        installationId: store.installationId,
      ),
    );
    } catch (_) {
      await store.close();
      rethrow;
    }
  }

  static Future<void> _ensureReceivingPreKeys(SecureSignalStore store) async {
    const minimumOneTimePreKeys = 50;
    const minimumKyberPreKeys = 20;

    final identity = await store.getIdentityKeyPair();
    const signedPreKeyRotation = Duration(days: 7);
    const signedPreKeyRetention = Duration(days: 30);
    final now = DateTime.now().toUtc();
    final signedIds = await store.getAllSignedPreKeyIds();
    final latestSignedId = signedIds.isEmpty
        ? 0
        : signedIds.reduce((a, b) => a > b ? a : b);
    final latestSignedRecord = latestSignedId == 0
        ? null
        : await store.loadSignedPreKey(latestSignedId);

    final latestSignedAt = latestSignedRecord == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(
            latestSignedRecord.timestamp().toInt(),
            isUtc: true,
          );
    final shouldRotateSignedPreKey =
        latestSignedAt == null ||
        now.difference(latestSignedAt) >= signedPreKeyRotation;
    final activeSignedPreKeyId = shouldRotateSignedPreKey
        ? latestSignedId + 1
        : latestSignedId;

    if (shouldRotateSignedPreKey) {
      final privateKey = PrivateKey.generate();
      final publicKey = privateKey.getPublicKey();
      final signature = identity.sign(
        message: publicKey.serialize().toList(),
      );
      final record = SignedPreKeyRecord(
        id: activeSignedPreKeyId,
        timestamp: BigInt.from(now.millisecondsSinceEpoch),
        publicKey: publicKey,
        privateKey: privateKey,
        signature: signature.toList(),
      );
      await store.storeSignedPreKey(activeSignedPreKeyId, record);
    }

    final retainedSignedIds = await store.getAllSignedPreKeyIds();
    for (final id in retainedSignedIds) {
      if (id == activeSignedPreKeyId) continue;
      final record = await store.loadSignedPreKey(id);
      if (record == null) continue;
      final createdAt = DateTime.fromMillisecondsSinceEpoch(
        record.timestamp().toInt(),
        isUtc: true,
      );
      if (now.difference(createdAt) > signedPreKeyRetention) {
        await store.removeSignedPreKey(id);
      }
    }

    var preKeyIds = await store.getAllPreKeyIds();
    var nextPreKeyId = preKeyIds.isEmpty
        ? 1
        : preKeyIds.reduce((a, b) => a > b ? a : b) + 1;
    while (preKeyIds.length < minimumOneTimePreKeys) {
      final allocatedId = await store.allocateNextId(
        'pre_key',
        minimumNext: nextPreKeyId,
      );
      final privateKey = PrivateKey.generate();
      final publicKey = privateKey.getPublicKey();
      final record = PreKeyRecord(
        id: allocatedId,
        publicKey: publicKey,
        privateKey: privateKey,
      );
      await store.storePreKey(allocatedId, record);
      nextPreKeyId = allocatedId + 1;
      preKeyIds = await store.getAllPreKeyIds();
    }

    var kyberIds = await store.getAllKyberPreKeyIds();
    var nextKyberId = kyberIds.isEmpty
        ? 1
        : kyberIds.reduce((a, b) => a > b ? a : b) + 1;
    while (kyberIds.length < minimumKyberPreKeys) {
      final allocatedId = await store.allocateNextId(
        'kyber_pre_key',
        minimumNext: nextKyberId,
      );
      final keyPair = KyberKeyPair.generate();
      final publicKey = keyPair.getPublicKey();
      final signature = identity.sign(message: publicKey.serialize().toList());
      final record = KyberPreKeyRecord.create(
        id: allocatedId,
        timestamp: BigInt.from(DateTime.now().toUtc().millisecondsSinceEpoch),
        keyPair: keyPair,
        signature: signature.toList(),
      );
      await store.storeKyberPreKey(allocatedId, record);
      nextKyberId = allocatedId + 1;
      kyberIds = await store.getAllKyberPreKeyIds();
    }
  }

  Future<List<Map<String, dynamic>>> fetchConversationDevices(
    String conversationId, {
    bool includeCurrentDevice = false,
  }) async {
    final rows = await _supabase.rpc<List<dynamic>>(
      'get_conversation_messaging_devices',
      params: {'p_conversation_id': conversationId},
    );
    return rows
        .map((row) => Map<String, dynamic>.from(row as Map))
        .where(
          (row) =>
              includeCurrentDevice || row['device_id'] != registration.deviceId,
        )
        .toList(growable: false);
  }

  Future<EncryptedDeviceEnvelope> encryptForDevice({
    required String conversationId,
    required String recipientDeviceId,
    required String recipientUserId,
    required int recipientProtocolDeviceId,
    required Uint8List plaintext,
  }) async {
    final address = ProtocolAddress(
      name: recipientUserId,
      deviceId: recipientProtocolDeviceId,
    );
    final addressKey = '$recipientUserId:$recipientProtocolDeviceId';
    final lock = _addressLocks.putIfAbsent(addressKey, Lock.new);

    return lock.synchronized(() async {
      final existingSession = await store.loadSession(address);
      final nowMillis = BigInt.from(
        DateTime.now().toUtc().millisecondsSinceEpoch,
      );
      final sessionIsUsable =
          existingSession?.hasUsableSenderChain(nowMillis: nowMillis) ?? false;

      if (!sessionIsUsable) {
        if (existingSession != null) {
          existingSession.archiveCurrentState();
          await store.storeSession(address, existingSession);
        }
        await _establishSession(
          conversationId: conversationId,
          recipientDeviceId: recipientDeviceId,
          recipientAddress: address,
        );
      }

      final message = await _newCipher().encrypt(address, plaintext);
      return EncryptedDeviceEnvelope(
        recipientDeviceId: recipientDeviceId,
        messageType: message.type.value,
        ciphertext: base64Encode(message.ciphertext),
      );
    });
  }

  Future<void> _establishSession({
    required String conversationId,
    required String recipientDeviceId,
    required ProtocolAddress recipientAddress,
  }) async {
    final bundleResponse = await _supabase.rpc<Map<String, dynamic>>(
      'claim_messaging_prekey_bundle',
      params: {
        'p_conversation_id': conversationId,
        'p_device_id': recipientDeviceId,
      },
    );

    final preKeyBundle = PreKeyBundle(
      registrationId: bundleResponse['registration_id'] as int,
      deviceId: recipientAddress.deviceId(),
      preKeyId: bundleResponse['one_time_pre_key_id'] as int?,
      preKeyPublic: _decodeOptional(bundleResponse['one_time_pre_key_public']),
      signedPreKeyId: bundleResponse['signed_pre_key_id'] as int,
      signedPreKeyPublic: _decodeRequired(
        bundleResponse['signed_pre_key_public'],
      ),
      signedPreKeySignature: _decodeRequired(
        bundleResponse['signed_pre_key_signature'],
      ),
      identityKey: _decodeRequired(bundleResponse['identity_public_key']),
      kyberPreKeyId: bundleResponse['kyber_pre_key_id'] as int,
      kyberPreKeyPublic: _decodeRequired(
        bundleResponse['kyber_pre_key_public'],
      ),
      kyberPreKeySignature: _decodeRequired(
        bundleResponse['kyber_pre_key_signature'],
      ),
    );

    final builder = SessionBuilder(
      localAddress: localAddress,
      sessionStore: store,
      identityKeyStore: store,
    );
    await builder.processPreKeyBundle(recipientAddress, preKeyBundle);
  }

  Future<String> sendEncryptedText({
    required String conversationId,
    required String text,
  }) async {
    final body = text.trim();
    if (body.isEmpty || body.length > 4000) {
      throw ArgumentError('Messages must contain 1–4000 characters.');
    }

    final devices = await fetchConversationDevices(conversationId);
    if (devices.isEmpty) {
      throw StateError(
        'No active encrypted messaging devices are registered in this conversation.',
      );
    }

    final plaintext = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'version': 1,
          'content_type': 'text',
          'body': body,
        }),
      ),
    );

    final envelopes = <EncryptedDeviceEnvelope>[];
    for (final device in devices) {
      envelopes.add(
        await encryptForDevice(
          conversationId: conversationId,
          recipientDeviceId: device['device_id'] as String,
          recipientUserId: device['user_id'] as String,
          recipientProtocolDeviceId: device['protocol_device_id'] as int,
          plaintext: plaintext,
        ),
      );
    }

    final messageId = await _supabase.rpc<String>(
      'create_encrypted_message',
      params: {
        'p_conversation_id': conversationId,
        'p_sender_device_id': registration.deviceId,
        'p_recipient_envelopes': [
          for (final envelope in envelopes) envelope.toMap(),
        ],
      },
    );

    // The sender's current device has no server-readable copy of its own
    // plaintext. Keep it only in the encrypted local SQLCipher database.
    await store.saveLocalMessage(
      messageId: messageId,
      conversationId: conversationId,
      plaintextPayload: plaintext,
      createdAt: DateTime.now().toUtc(),
    );
    return messageId;
  }

  Future<Map<String, dynamic>?> decodeMessagePayload({
    required String messageId,
    required String conversationId,
    String? senderUserId,
    int? senderProtocolDeviceId,
    int? messageType,
    String? ciphertext,
  }) async {
    final hasCachedPayload =
        (await store.loadLocalMessages([messageId]))[messageId] != null;
    if (!hasCachedPayload &&
        (senderUserId == null ||
            senderProtocolDeviceId == null ||
            messageType == null ||
            ciphertext == null)) {
      return null;
    }

    final lockKey = hasCachedPayload
        ? 'local-cache:$messageId'
        : '${senderUserId!}:${senderProtocolDeviceId!}';
    final lock = _addressLocks.putIfAbsent(lockKey, Lock.new);

    return lock.synchronized(() async {
      // Re-check the local cache after entering the ratchet lock. Concurrent
      // inbox refreshes must not decrypt the same ciphertext twice.
      final cached = await store.loadLocalMessages([messageId]);
      final cachedPayload = cached[messageId];
      if (cachedPayload == null &&
          (senderUserId == null ||
              senderProtocolDeviceId == null ||
              messageType == null ||
              ciphertext == null)) {
        return null;
      }

      final plaintext = cachedPayload ??
          await _decryptEnvelopeUnlocked(
            senderUserId: senderUserId!,
            senderProtocolDeviceId: senderProtocolDeviceId!,
            messageType: messageType!,
            ciphertext: ciphertext!,
          );

      if (cachedPayload == null) {
        await store.saveLocalMessage(
          messageId: messageId,
          conversationId: conversationId,
          plaintextPayload: plaintext,
          createdAt: DateTime.now().toUtc(),
        );
      }

      final decoded = jsonDecode(utf8.decode(plaintext));
      if (decoded is! Map<String, dynamic> || decoded['version'] != 1) {
        throw const FormatException('Unsupported encrypted message payload.');
      }
      return decoded;
    });
  }

  Future<Uint8List> decryptEnvelope({
    required String senderUserId,
    required int senderProtocolDeviceId,
    required int messageType,
    required String ciphertext,
  }) async {
    final key = '$senderUserId:$senderProtocolDeviceId';
    final lock = _addressLocks.putIfAbsent(key, Lock.new);
    return lock.synchronized(
      () => _decryptEnvelopeUnlocked(
        senderUserId: senderUserId,
        senderProtocolDeviceId: senderProtocolDeviceId,
        messageType: messageType,
        ciphertext: ciphertext,
      ),
    );
  }

  Future<Uint8List> _decryptEnvelopeUnlocked({
    required String senderUserId,
    required int senderProtocolDeviceId,
    required int messageType,
    required String ciphertext,
  }) async {
    final address = ProtocolAddress(
      name: senderUserId,
      deviceId: senderProtocolDeviceId,
    );
    final encrypted = CiphertextMessage.fromRaw(
      messageType: messageType,
      ciphertext: Uint8List.fromList(base64Decode(ciphertext)),
    );
    return _newCipher().decrypt(address, encrypted);
  }

  SessionCipher _newCipher() => SessionCipher(
    localAddress: localAddress,
    sessionStore: store,
    identityKeyStore: store,
    preKeyStore: store,
    signedPreKeyStore: store,
    kyberPreKeyStore: store,
  );

  static Uint8List _decodeRequired(Object? value) {
    if (value is! String || value.isEmpty) {
      throw const FormatException('The encrypted messaging key bundle is incomplete.');
    }
    return Uint8List.fromList(base64Decode(value));
  }

  static Uint8List? _decodeOptional(Object? value) {
    if (value == null) return null;
    if (value is! String || value.isEmpty) {
      throw const FormatException('The optional pre-key is malformed.');
    }
    return Uint8List.fromList(base64Decode(value));
  }

  Future<void> close() async {
    _instances.remove(userId);
    await store.close();
  }
}
