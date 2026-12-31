import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/common/backup_crypto.dart';

void main() {
  group('BackupCrypto', () {
    test('round-trips plaintext zip bytes without leaking content', () async {
      final plain = Uint8List.fromList(utf8.encode('SESSDATA=top-secret-cookie-payload'));
      final envelope = await BackupCrypto.encrypt(
        plain,
        'correct-horse-battery-staple',
        iterations: 10000,
      );

      expect(BackupCrypto.isEncryptedEnvelope(envelope), isTrue);
      expect(utf8.decode(envelope), isNot(contains('top-secret-cookie-payload')));

      final decrypted = await BackupCrypto.decrypt(
        envelope,
        'correct-horse-battery-staple',
      );
      expect(decrypted, plain);
    });

    test('rejects wrong passphrase and tampered ciphertext', () async {
      final plain = Uint8List.fromList(utf8.encode('{"account":"bilibili"}'));
      final envelope = await BackupCrypto.encrypt(
        plain,
        'right-passphrase',
        iterations: 10000,
      );

      await expectLater(
        () => BackupCrypto.decrypt(envelope, 'wrong-passphrase'),
        throwsA(isA<BackupCryptoException>()),
      );

      final decoded = jsonDecode(utf8.decode(envelope)) as Map<String, dynamic>;
      final cipherBytes = base64Decode(decoded['ciphertext'] as String);
      cipherBytes[0] ^= 0xff;
      decoded['ciphertext'] = base64Encode(cipherBytes);
      final tampered = Uint8List.fromList(utf8.encode(jsonEncode(decoded)));

      await expectLater(
        () => BackupCrypto.decrypt(tampered, 'right-passphrase'),
        throwsA(isA<BackupCryptoException>()),
      );
    });

    test('distinguishes legacy zip header from encrypted envelope', () {
      expect(BackupCrypto.isEncryptedEnvelope([0x50, 0x4b, 0x03, 0x04, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
          isFalse);
      expect(BackupCrypto.isEncryptedEnvelope(utf8.encode('not-json-at-all-123456789')), isFalse);
    });
  });
}
