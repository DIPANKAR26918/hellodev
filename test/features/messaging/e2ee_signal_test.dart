import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:libsignal/libsignal.dart';

void main() {
  setUpAll(LibSignal.init);
  tearDownAll(LibSignal.cleanup);

  test('Signal pre-key setup decrypts a message through the ratchet', () async {
    final aliceIdentity = IdentityKeyPair.generate();
    final bobIdentity = IdentityKeyPair.generate();
    const aliceRegistrationId = 1011;
    const bobRegistrationId = 2022;

    final aliceAddress = ProtocolAddress(name: 'alice-user-id', deviceId: 1);
    final bobAddress = ProtocolAddress(name: 'bob-user-id', deviceId: 1);

    final aliceSessionStore = InMemorySessionStore();
    final bobSessionStore = InMemorySessionStore();
    final aliceIdentityStore = InMemoryIdentityKeyStore(
      aliceIdentity,
      aliceRegistrationId,
    );
    final bobIdentityStore = InMemoryIdentityKeyStore(
      bobIdentity,
      bobRegistrationId,
    );

    final alicePreKeyStore = InMemoryPreKeyStore();
    final bobPreKeyStore = InMemoryPreKeyStore();
    final aliceSignedPreKeyStore = InMemorySignedPreKeyStore();
    final bobSignedPreKeyStore = InMemorySignedPreKeyStore();
    final aliceKyberPreKeyStore = InMemoryKyberPreKeyStore();
    final bobKyberPreKeyStore = InMemoryKyberPreKeyStore();

    final oneTimePrivateKey = PrivateKey.generate();
    final oneTimeRecord = PreKeyRecord(
      id: 1,
      publicKey: oneTimePrivateKey.getPublicKey(),
      privateKey: oneTimePrivateKey,
    );
    await bobPreKeyStore.storePreKey(1, oneTimeRecord);

    final signedPrivateKey = PrivateKey.generate();
    final signedPublicKey = signedPrivateKey.getPublicKey();
    final signedSignature = bobIdentity.sign(
      message: signedPublicKey.serialize().toList(),
    );
    final signedRecord = SignedPreKeyRecord(
      id: 1,
      timestamp: BigInt.from(DateTime.now().toUtc().millisecondsSinceEpoch),
      publicKey: signedPublicKey,
      privateKey: signedPrivateKey,
      signature: signedSignature.toList(),
    );
    await bobSignedPreKeyStore.storeSignedPreKey(1, signedRecord);

    final kyberKeyPair = KyberKeyPair.generate();
    final kyberPublicKey = kyberKeyPair.getPublicKey();
    final kyberSignature = bobIdentity.sign(
      message: kyberPublicKey.serialize().toList(),
    );
    final kyberRecord = KyberPreKeyRecord.create(
      id: 1,
      timestamp: BigInt.from(DateTime.now().toUtc().millisecondsSinceEpoch),
      keyPair: kyberKeyPair,
      signature: kyberSignature.toList(),
    );
    await bobKyberPreKeyStore.storeKyberPreKey(1, kyberRecord);

    final bundle = PreKeyBundle(
      registrationId: bobRegistrationId,
      deviceId: bobAddress.deviceId(),
      preKeyId: oneTimeRecord.id(),
      preKeyPublic: oneTimeRecord.publicKey(),
      signedPreKeyId: signedRecord.id(),
      signedPreKeyPublic: signedRecord.publicKey(),
      signedPreKeySignature: signedRecord.signature(),
      identityKey: bobIdentity.publicKey,
      kyberPreKeyId: kyberRecord.id(),
      kyberPreKeyPublic: kyberRecord.getPublicKey().serialize(),
      kyberPreKeySignature: kyberRecord.signature(),
    );

    final builder = SessionBuilder(
      localAddress: aliceAddress,
      sessionStore: aliceSessionStore,
      identityKeyStore: aliceIdentityStore,
    );
    await builder.processPreKeyBundle(bobAddress, bundle);

    final aliceCipher = SessionCipher(
      localAddress: aliceAddress,
      sessionStore: aliceSessionStore,
      identityKeyStore: aliceIdentityStore,
      preKeyStore: alicePreKeyStore,
      signedPreKeyStore: aliceSignedPreKeyStore,
      kyberPreKeyStore: aliceKyberPreKeyStore,
    );
    final bobCipher = SessionCipher(
      localAddress: bobAddress,
      sessionStore: bobSessionStore,
      identityKeyStore: bobIdentityStore,
      preKeyStore: bobPreKeyStore,
      signedPreKeyStore: bobSignedPreKeyStore,
      kyberPreKeyStore: bobKyberPreKeyStore,
    );

    final plaintext = Uint8List.fromList(utf8.encode('HelloDev secure message'));
    final encrypted = await aliceCipher.encrypt(bobAddress, plaintext);
    final decrypted = await bobCipher.decrypt(aliceAddress, encrypted);

    expect(decrypted, orderedEquals(plaintext));
    expect(await bobPreKeyStore.containsPreKey(1), isFalse);
    expect(await aliceSessionStore.containsSession(bobAddress), isTrue);
    expect(await bobSessionStore.containsSession(aliceAddress), isTrue);
  });

  test('AES-256-GCM-SIV authenticates encrypted attachment bytes', () {
    final key = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));
    final nonce = Uint8List.fromList(List<int>.generate(12, (i) => 99 - i));
    final associatedData = Uint8List.fromList(utf8.encode('conversation-1'));
    final plaintext = Uint8List.fromList(utf8.encode('encrypted image bytes'));
    final cipher = Aes256GcmSiv(key: key);

    try {
      final encrypted = cipher.encrypt(
        plaintext: plaintext,
        nonce: nonce,
        associatedData: associatedData,
      );
      final decrypted = cipher.decrypt(
        ciphertext: encrypted,
        nonce: nonce,
        associatedData: associatedData,
      );

      expect(decrypted, orderedEquals(plaintext));
      expect(encrypted, isNot(orderedEquals(plaintext)));
    } finally {
      cipher.dispose();
    }
  });
}
