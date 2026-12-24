import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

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
    required String userId,
    required SecureSignalStore store,
    required E2eeDeviceRegistration registration,
  }) : _supabase = supabase,
       userId = userId,
       store = store,
       registration = registration {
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

  static Future<SignalE2eeClient> open(SupabaseClient supabase) async {
    await LibSignal.init();
    final currentUser = supabase.auth.currentUser;
    if (currentUser == null) {
      throw const AuthException('Sign in to enable encrypted messaging.');
    }

    final store = await SecureSignalStore.open(currentUser.id);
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
      userId: currentUser.id,
      store: store,
      registration: E2eeDeviceRegistration(
        deviceId: deviceId,
        protocolDeviceId: protocolDeviceId,
        installationId: store.installationId,
      ),
    );
  }

  static Future<void> _ensureReceivingPreKeys(SecureSignalStore store) async {
    const minimumOneTimePreKeys = 50;
    const minimumKyberPreKeys = 20;

    final identity = await store.getIdentityKeyPair();
    var signedIds = await store.getAllSignedPreKeyIds();
    if (signedIds.isEmpty) {
      final privateKey = PrivateKey.generate();
      final publicKey = privateKey.getPublicKey();
      final signature = identity.sign(
        message: publicKey.serialize().toList(),
      );
      final record = SignedPreKeyRecord(
        id: 1,
        timestamp: BigInt.from(DateTime.now().toUtc().millisecondsSinceEpoch),
        publicKey: publicKey,
        privateKey: privateKey,
        signature: signature.toList(),
      );
      await store.storeSignedPreKey(1, record);
      signedIds = [1];
    }

    var preKeyIds = await store.getAllPreKeyIds();
    var nextPreKeyId = preKeyIds.isEmpty
        ? 1
        : preKeyIds.reduce((a, b) => a > b ? a : b) + 1;
    while (preKeyIds.length < minimumOneTimePreKeys) {
      final privateKey = PrivateKey.generate();
      final publicKey = privateKey.getPublicKey();
      final record = PreKeyRecord(
        id: nextPreKeyId,
        publicKey: publicKey,
        privateKey: privateKey,
      );
      await store.storePreKey(nextPreKeyId, record);
      nextPreKeyId++;
      preKeyIds = await store.getAllPreKeyIds();
    }

    var kyberIds = await store.getAllKyberPreKeyIds();
    var nextKyberId = kyberIds.isEmpty
        ? 1
        : kyberIds.reduce((a, b) => a > b ? a : b) + 1;
    while (kyberIds.length < minimumKyberPreKeys) {
      final keyPair = KyberKeyPair.generate();
      final publicKey = keyPair.getPublicKey();
      final signature = identity.sign(message: publicKey.serialize().toList());
      final record = KyberPreKeyRecord.create(
        id: nextKyberId,
        timestamp: BigInt.from(DateTime.now().toUtc().millisecondsSinceEpoch),
        keyPair: keyPair,
        signature: signature.toList(),
      );
      await store.storeKyberPreKey(nextKyberId, record);
      nextKyberId++;
      kyberIds = await store.getAllKyberPreKeyIds();
    }
  }

  Future<List<Map<String, dynamic>>> fetchConversationDevices(
    String conversationId,
  ) async {
    final rows = await _supabase.rpc<List<dynamic>>(
      'get_conversation_messaging_devices',
      params: {'p_conversation_id': conversationId},
    );
    return rows
        .map((row) => Map<String, dynamic>.from(row as Map))
        .where(
          (row) => row['device_id'] != registration.deviceId,
        )
        .toList(growable: false);
  }

  Future<EncryptedDeviceEnvelope> encryptForDevice({
    required String conversationId,
    required String recipientDeviceId,
    required Uint8List plaintext,
  }) async {
    final bundleResponse = await _supabase.rpc<Map<String, dynamic>>(
      'claim_messaging_prekey_bundle',
      params: {
        'p_conversation_id': conversationId,
        'p_device_id': recipientDeviceId,
      },
    );

    final recipientUserId = bundleResponse['user_id'] as String;
    final recipientProtocolId = bundleResponse['protocol_device_id'] as int;
    final address = ProtocolAddress(
      name: recipientUserId,
      deviceId: recipientProtocolId,
    );
    final addressKey = recipientUserId + ':' + recipientProtocolId.toString();
    final lock = _addressLocks.putIfAbsent(addressKey, Lock.new);

    return lock.synchronized(() async {
      final preKeyBundle = PreKeyBundle(
        registrationId: bundleResponse['registration_id'] as int,
        deviceId: recipientProtocolId,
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

      final sessionStore = store;
      if (!await sessionStore.containsSession(address)) {
        final builder = SessionBuilder(
          localAddress: localAddress,
          sessionStore: sessionStore,
          identityKeyStore: sessionStore,
        );
        await builder.processPreKeyBundle(address, preKeyBundle);
      }

      final cipher = _newCipher();
      final message = await cipher.encrypt(address, plaintext);
      return EncryptedDeviceEnvelope(
        recipientDeviceId: recipientDeviceId,
        messageType: message.type.value,
        ciphertext: base64Encode(message.ciphertext),
      );
    });
  }

  Future<Uint8List> decryptEnvelope({
    required String senderUserId,
    required int senderProtocolDeviceId,
    required int messageType,
    required String ciphertext,
  }) async {
    final address = ProtocolAddress(
      name: senderUserId,
      deviceId: senderProtocolDeviceId,
    );
    final key = senderUserId + ':' + senderProtocolDeviceId.toString();
    final lock = _addressLocks.putIfAbsent(key, Lock.new);
    return lock.synchronized(() async {
      final encrypted = CiphertextMessage.fromRaw(
        messageType: messageType,
        ciphertext: Uint8List.fromList(base64Decode(ciphertext)),
      );
      return _newCipher().decrypt(address, encrypted);
    });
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

  Future<void> close() => store.close();
}
