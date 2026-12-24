import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:libsignal/libsignal.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart';
import 'package:synchronized/synchronized.dart';

/// Durable, encrypted-at-rest storage for every Signal Protocol store.
///
/// The SQLCipher database key is held by Android Keystore / iOS Keychain
/// through flutter_secure_storage. Ratchet and pre-key records never go to
/// Supabase.
class SecureSignalStore
    implements
        SessionStore,
        IdentityKeyStore,
        PreKeyStore,
        SignedPreKeyStore,
        KyberPreKeyStore,
        SenderKeyStore {
  SecureSignalStore._({
    required this.userId,
    required this.installationId,
    required Database database,
  }) : _database = database;

  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
      synchronizable: false,
    ),
  );
  static const _databaseVersion = 1;
  static const _databasePrefix = 'hellodev_signal_';
  static const _databaseKeyPrefix = 'hellodev_signal_db_key_';
  static const _installationKeyPrefix = 'hellodev_signal_installation_';

  final String userId;
  final String installationId;
  final Database _database;
  final Lock _writeLock = Lock();

  IdentityKeyPair? _identityKeyPair;
  int? _registrationId;

  static Future<SecureSignalStore> open(String userId) async {
    if (userId.isEmpty) {
      throw ArgumentError.value(userId, 'userId', 'Cannot be empty.');
    }

    final databasePath = p.join(
      await getDatabasesPath(),
      '$_databasePrefix$userId.db',
    );
    final databaseKeyName = '$_databaseKeyPrefix$userId';
    var databasePassword = await _storage.read(key: databaseKeyName);
    if (databasePassword == null || databasePassword.length < 40) {
      // The SQLCipher file may have been restored from a device backup while
      // this-device-only Keychain/Keystore material was not. Never try opening
      // that stale ratchet database with a newly generated password: discard
      // the orphaned copy and establish fresh Signal sessions instead.
      if (await databaseExists(databasePath)) {
        await deleteDatabase(databasePath);
      }
      databasePassword = _randomHex(32);
      await _storage.write(key: databaseKeyName, value: databasePassword);
    }

    final installationKeyName = '$_installationKeyPrefix$userId';
    var installationId = await _storage.read(key: installationKeyName);
    if (installationId == null || installationId.isEmpty) {
      installationId = _randomHex(16);
      await _storage.write(key: installationKeyName, value: installationId);
    }

    final database = await openDatabase(
      databasePath,
      password: databasePassword,
      version: _databaseVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
        await db.execute('PRAGMA secure_delete = ON');
        await db.execute('PRAGMA synchronous = FULL');
        await db.execute('PRAGMA cipher_memory_security = ON');
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE signal_records (
            store_name TEXT NOT NULL,
            record_key TEXT NOT NULL,
            record_value BLOB NOT NULL,
            PRIMARY KEY (store_name, record_key)
          )
        ''');
        await db.execute('''
          CREATE TABLE signal_local_messages (
            message_id TEXT PRIMARY KEY,
            conversation_id TEXT NOT NULL,
            plaintext_payload BLOB NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE INDEX signal_local_messages_conversation_idx
          ON signal_local_messages(conversation_id, created_at DESC)
        ''');
      },
    );

    final store = SecureSignalStore._(
      userId: userId,
      installationId: installationId,
      database: database,
    );
    await store.initializeIdentity();
    return store;
  }

  static String _randomHex(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256))
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  static Uint8List _utf8(String value) => Uint8List.fromList(utf8.encode(value));

  static String _sessionKey(ProtocolAddress address) =>
      '${address.name()}:${address.deviceId()}';

  Future<Uint8List?> _read(String storeName, String key) async {
    final rows = await _database.query(
      'signal_records',
      columns: ['record_value'],
      where: 'store_name = ? AND record_key = ?',
      whereArgs: [storeName, key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Uint8List.fromList(rows.first['record_value'] as Uint8List);
  }

  Future<void> _write(
    String storeName,
    String key,
    List<int> value,
  ) async {
    final bytes = Uint8List.fromList(value);
    try {
      await _writeLock.synchronized(() async {
        await _database.transaction((txn) async {
          await txn.insert(
            'signal_records',
            {
              'store_name': storeName,
              'record_key': key,
              'record_value': bytes,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        });
      });
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  /// Takes ownership of a newly serialized secret buffer and wipes it
  /// immediately after the SQLCipher transaction has persisted its copy.
  Future<void> _writeSensitive(
    String storeName,
    String key,
    Uint8List value,
  ) async {
    final secureBytes = SecureBytes.wrap(value);
    try {
      await _write(storeName, key, secureBytes.bytes);
    } finally {
      secureBytes.dispose();
    }
  }

  /// Persists fresh serialized key material, then wipes the caller's
  /// temporary serialization buffer as well as the database-write copy.
  Future<void> _writeSensitive(
    String storeName,
    String key,
    Uint8List value,
  ) async {
    try {
      await _write(storeName, key, value);
    } finally {
      value.fillRange(0, value.length, 0);
    }
  }

  Future<bool> _has(String storeName, String key) async {
    final rows = await _database.query(
      'signal_records',
      columns: ['record_key'],
      where: 'store_name = ? AND record_key = ?',
      whereArgs: [storeName, key],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> _remove(String storeName, String key) async {
    await _writeLock.synchronized(() async {
      await _database.transaction((txn) async {
        await txn.delete(
          'signal_records',
          where: 'store_name = ? AND record_key = ?',
          whereArgs: [storeName, key],
        );
      });
    });
  }

  /// Allocates a monotonically increasing key ID. Consumed pre-key
  /// records are deleted, so deriving the next ID only from live records can
  /// reuse IDs that the server has already marked as claimed.
  Future<int> allocateNextId(
    String namespace, {
    required int minimumNext,
  }) async {
    return _writeLock.synchronized(() async {
      return _database.transaction((txn) async {
        final rows = await txn.query(
          'signal_records',
          columns: ['record_value'],
          where: 'store_name = ? AND record_key = ?',
          whereArgs: ['counter', namespace],
          limit: 1,
        );
        final savedNext = rows.isEmpty
            ? minimumNext
            : int.tryParse(utf8.decode(rows.first['record_value'] as Uint8List)) ??
                  minimumNext;
        final allocated = savedNext < minimumNext ? minimumNext : savedNext;
        await txn.insert(
          'signal_records',
          {
            'store_name': 'counter',
            'record_key': namespace,
            'record_value': _utf8((allocated + 1).toString()),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        return allocated;
      });
    });
  }

  Future<List<int>> _keys(String storeName) async {
    final rows = await _database.query(
      'signal_records',
      columns: ['record_key'],
      where: 'store_name = ?',
      whereArgs: [storeName],
      orderBy: 'record_key',
    );
    return rows.map((row) => int.parse(row['record_key'] as String)).toList();
  }

  /// Creates a device identity on first use, then restores the same identity
  /// and registration ID on subsequent launches.
  Future<void> initializeIdentity() async {
    final storedIdentity = await _read('identity', 'local');
    if (storedIdentity == null) {
      final generated = IdentityKeyPair.generate();
      await _writeSensitive('identity', 'local', generated.serialize());
      _identityKeyPair = generated;
    } else {
      _identityKeyPair = IdentityKeyPair.deserialize(
        bytes: storedIdentity.toList(),
      );
    }

    final storedRegistrationId = await _read('identity', 'registration_id');
    if (storedRegistrationId == null) {
      final random = Random.secure();
      final registrationId = random.nextInt(16382) + 1;
      await _write(
        'identity',
        'registration_id',
        _utf8(registrationId.toString()),
      );
      _registrationId = registrationId;
    } else {
      _registrationId = int.parse(utf8.decode(storedRegistrationId));
    }
  }

  /// Saves plaintext only inside the encrypted SQLCipher database. Supabase
  /// receives ciphertext; this local cache lets the sending device see its own
  /// message without sending an extra copy of the message to itself.
  Future<void> saveLocalMessage({
    required String messageId,
    required String conversationId,
    required Uint8List plaintextPayload,
    required DateTime createdAt,
  }) async {
    final bytes = Uint8List.fromList(plaintextPayload);
    try {
      await _writeLock.synchronized(() async {
        await _database.transaction((txn) async {
          await txn.insert(
            'signal_local_messages',
            {
              'message_id': messageId,
              'conversation_id': conversationId,
              'plaintext_payload': bytes,
              'created_at': createdAt.toUtc().toIso8601String(),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        });
      });
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  Future<Map<String, Uint8List>> loadLocalMessages(
    List<String> messageIds,
  ) async {
    if (messageIds.isEmpty) return const {};
    final rows = await _database.query(
      'signal_local_messages',
      columns: ['message_id', 'plaintext_payload'],
      where: 'message_id IN (${List<String>.filled(messageIds.length, '?').join(',')})',
      whereArgs: messageIds,
    );
    return {
      for (final row in rows)
        row['message_id'] as String: Uint8List.fromList(
          row['plaintext_payload'] as Uint8List,
        ),
    };
  }

  Future<void> deleteLocalMessage(String messageId) async {
    await _writeLock.synchronized(() async {
      await _database.transaction((txn) async {
        await txn.delete(
          'signal_local_messages',
          where: 'message_id = ?',
          whereArgs: [messageId],
        );
      });
    });
  }

  Future<void> deleteLocalMessagesForConversation(String conversationId) async {
    await _writeLock.synchronized(() async {
      await _database.transaction((txn) async {
        await txn.delete(
          'signal_local_messages',
          where: 'conversation_id = ?',
          whereArgs: [conversationId],
        );
      });
    });
  }

  Future<void> close() async {
    _identityKeyPair?.dispose();
    _identityKeyPair = null;
    await _database.close();
  }

  @override
  Future<SessionRecord?> loadSession(ProtocolAddress address) async {
    final bytes = await _read('session', _sessionKey(address));
    if (bytes == null) return null;
    try {
      return SessionRecord.deserialize(bytes: bytes);
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  @override
  Future<void> storeSession(
    ProtocolAddress address,
    SessionRecord record,
  ) => _writeSensitive('session', _sessionKey(address), record.serialize());

  @override
  Future<bool> containsSession(ProtocolAddress address) =>
      _has('session', _sessionKey(address));

  @override
  Future<void> deleteSession(ProtocolAddress address) =>
      _remove('session', _sessionKey(address));

  @override
  Future<void> deleteAllSessions(String name) async {
    await _writeLock.synchronized(() async {
      await _database.transaction((txn) async {
        await txn.delete(
          'signal_records',
          where: 'store_name = ? AND record_key LIKE ?',
          whereArgs: ['session', '$name:%'],
        );
      });
    });
  }

  @override
  Future<List<int>> getSubDeviceSessions(String name) async {
    final prefix = '$name:';
    final rows = await _database.query(
      'signal_records',
      columns: ['record_key'],
      where: 'store_name = ? AND record_key LIKE ?',
      whereArgs: ['session', '$prefix%'],
    );
    return rows
        .map(
          (row) => int.parse(
            (row['record_key'] as String).substring(prefix.length),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<IdentityKeyPair> getIdentityKeyPair() async {
    final current = _identityKeyPair;
    if (current != null) return current;
    final bytes = await _read('identity', 'local');
    if (bytes == null) {
      throw StateError('The local Signal identity key is missing.');
    }
    try {
      final restored = IdentityKeyPair.deserialize(bytes: bytes);
      _identityKeyPair = restored;
      return restored;
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  @override
  Future<int> getLocalRegistrationId() async {
    final current = _registrationId;
    if (current != null) return current;
    final bytes = await _read('identity', 'registration_id');
    if (bytes == null) {
      throw StateError('The Signal registration ID is missing.');
    }
    final restored = int.parse(utf8.decode(bytes));
    _registrationId = restored;
    return restored;
  }

  @override
  Future<bool> saveIdentity(
    ProtocolAddress address,
    PublicKey identityKey,
  ) async {
    final key = _sessionKey(address);
    final existing = await getIdentity(address);
    if (existing == null) {
      await _write('remote_identity', key, identityKey.serialize());
      return true;
    }

    final unchanged = existing.equals(other: identityKey);
    existing.dispose();
    if (!unchanged) {
      // Never replace an existing identity silently. The UI must make a
      // changed-key event visible and require a separate verification action.
      throw StateError(
        'The identity key for ${address.name()} changed. Verify this contact.',
      );
    }
    return false;
  }

  @override
  Future<PublicKey?> getIdentity(ProtocolAddress address) async {
    final bytes = await _read('remote_identity', _sessionKey(address));
    if (bytes == null) return null;
    return PublicKey.deserialize(bytes: bytes);
  }

  @override
  Future<bool> isTrustedIdentity(
    ProtocolAddress address,
    PublicKey identityKey,
    Direction direction,
  ) async {
    final existing = await getIdentity(address);
    if (existing == null) return true; // Trust on first use.
    final unchanged = existing.equals(other: identityKey);
    existing.dispose();
    return unchanged;
  }

  @override
  Future<PreKeyRecord?> loadPreKey(int preKeyId) async {
    final bytes = await _read('pre_key', preKeyId.toString());
    if (bytes == null) return null;
    try {
      return PreKeyRecord.deserialize(bytes: bytes);
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  @override
  Future<void> storePreKey(int preKeyId, PreKeyRecord record) =>
      _writeSensitive('pre_key', preKeyId.toString(), record.serialize());

  @override
  Future<bool> containsPreKey(int preKeyId) =>
      _has('pre_key', preKeyId.toString());

  @override
  Future<void> removePreKey(int preKeyId) =>
      _remove('pre_key', preKeyId.toString());

  @override
  Future<List<int>> getAllPreKeyIds() => _keys('pre_key');

  @override
  Future<SignedPreKeyRecord?> loadSignedPreKey(int signedPreKeyId) async {
    final bytes = await _read('signed_pre_key', signedPreKeyId.toString());
    if (bytes == null) return null;
    try {
      return SignedPreKeyRecord.deserialize(bytes: bytes);
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  @override
  Future<void> storeSignedPreKey(
    int signedPreKeyId,
    SignedPreKeyRecord record,
  ) => _writeSensitive(
    'signed_pre_key',
    signedPreKeyId.toString(),
    record.serialize(),
  );

  @override
  Future<bool> containsSignedPreKey(int signedPreKeyId) =>
      _has('signed_pre_key', signedPreKeyId.toString());

  @override
  Future<void> removeSignedPreKey(int signedPreKeyId) =>
      _remove('signed_pre_key', signedPreKeyId.toString());

  @override
  Future<List<int>> getAllSignedPreKeyIds() => _keys('signed_pre_key');

  @override
  Future<KyberPreKeyRecord?> loadKyberPreKey(int kyberPreKeyId) async {
    final used = await _read('kyber_used', kyberPreKeyId.toString());
    final lastResort =
        await _read('kyber_last_resort', kyberPreKeyId.toString()) != null;
    if (used != null && !lastResort) return null;
    final bytes = await _read('kyber_pre_key', kyberPreKeyId.toString());
    if (bytes == null) return null;
    try {
      return KyberPreKeyRecord.deserialize(bytes: bytes);
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  @override
  Future<void> storeKyberPreKey(
    int kyberPreKeyId,
    KyberPreKeyRecord record,
  ) => _writeSensitive(
    'kyber_pre_key',
    kyberPreKeyId.toString(),
    record.serialize(),
  );

  Future<void> storeLastResortKyberPreKey(
    int kyberPreKeyId,
    KyberPreKeyRecord record,
  ) async {
    await storeKyberPreKey(kyberPreKeyId, record);
    await _write('kyber_last_resort', kyberPreKeyId.toString(), [1]);
  }

  @override
  Future<bool> containsKyberPreKey(int kyberPreKeyId) =>
      _has('kyber_pre_key', kyberPreKeyId.toString());

  @override
  Future<bool> markKyberPreKeyUsed(
    int kyberPreKeyId,
    int signedPreKeyId,
    PublicKey baseKey,
  ) async {
    final base = base64Encode(baseKey.serialize());
    final agreementKey = '$kyberPreKeyId/$signedPreKeyId/$base';

    // The replay check, durable agreement marker and one-time key retirement
    // must be atomic. A read-then-write sequence outside one transaction lets
    // two concurrent inbound messages accept the same PQXDH agreement.
    return _writeLock.synchronized(() async {
      return _database.transaction((txn) async {
        final existing = await txn.query(
          'signal_records',
          columns: ['record_key'],
          where: 'store_name = ? AND record_key = ?',
          whereArgs: ['kyber_agreement', agreementKey],
          limit: 1,
        );
        if (existing.isNotEmpty) return false;

        final lastResortRows = await txn.query(
          'signal_records',
          columns: ['record_key'],
          where: 'store_name = ? AND record_key = ?',
          whereArgs: ['kyber_last_resort', kyberPreKeyId.toString()],
          limit: 1,
        );
        final isLastResort = lastResortRows.isNotEmpty;

        await txn.insert(
          'signal_records',
          {
            'store_name': 'kyber_agreement',
            'record_key': agreementKey,
            'record_value': Uint8List.fromList([1]),
          },
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
        await txn.insert(
          'signal_records',
          {
            'store_name': 'kyber_used',
            'record_key': kyberPreKeyId.toString(),
            'record_value': Uint8List.fromList([1]),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

        if (!isLastResort) {
          await txn.delete(
            'signal_records',
            where: 'store_name = ? AND record_key = ?',
            whereArgs: ['kyber_pre_key', kyberPreKeyId.toString()],
          );
        }
        return true;
      });
    });
  }

  @override
  Future<void> removeKyberPreKey(int kyberPreKeyId) async {
    await _remove('kyber_pre_key', kyberPreKeyId.toString());
    await _remove('kyber_used', kyberPreKeyId.toString());
    await _remove('kyber_last_resort', kyberPreKeyId.toString());
  }

  @override
  Future<List<int>> getAllKyberPreKeyIds() => _keys('kyber_pre_key');

  String _senderKeyId(SenderKeyName senderKeyName) =>
      '${senderKeyName.sender.name()}:${senderKeyName.sender.deviceId()}:${senderKeyName.distributionId}';

  @override
  Future<Uint8List?> loadSenderKey(SenderKeyName senderKeyName) =>
      _read('sender_key', _senderKeyId(senderKeyName));

  @override
  Future<void> storeSenderKey(
    SenderKeyName senderKeyName,
    Uint8List record,
  ) => _writeSensitive(
    'sender_key',
    _senderKeyId(senderKeyName),
    Uint8List.fromList(record),
  );
}
