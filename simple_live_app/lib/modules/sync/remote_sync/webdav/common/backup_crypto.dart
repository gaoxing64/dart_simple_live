import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

class BackupCryptoException implements Exception {
  final String message;
  const BackupCryptoException(this.message);

  @override
  String toString() => message;
}

/// WebDAV 备份端到端认证加密（PBKDF2-HMAC-SHA256 + AES-256-GCM）。
///
/// 信封格式（UTF-8 JSON，不含任何明文业务数据）：
/// ```json
/// {
///   "format": "golive-backup",
///   "version": 2,
///   "kdf": "pbkdf2-sha256",
///   "iterations": 210000,
///   "salt": "<base64>",
///   "cipher": "aes-256-gcm",
///   "nonce": "<base64>",
///   "mac": "<base64>",
///   "ciphertext": "<base64>"
/// }
/// ```
class BackupCrypto {
  BackupCrypto._();

  static const String formatId = 'golive-backup';
  static const int currentVersion = 2;
  static const String kdfName = 'pbkdf2-sha256';
  static const String cipherName = 'aes-256-gcm';
  static const int defaultIterations = 210000;
  static const int saltLength = 16;
  static const int nonceLength = 12;

  /// 快速判断字节数组是否为本应用加密信封（而非旧版明文 ZIP）。
  static bool isEncryptedEnvelope(List<int> bytes) {
    if (bytes.length < 20) {
      return false;
    }
    // ZIP 文件以 PK\x03\x04 开头，可直接短路
    if (bytes[0] == 0x50 && bytes[1] == 0x4b) {
      return false;
    }
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      return decoded is Map && decoded['format'] == formatId && decoded['version'] == currentVersion;
    } catch (_) {
      return false;
    }
  }

  /// 使用用户口令将明文备份（ZIP 字节）加密为认证信封字节。
  static Future<Uint8List> encrypt(
    Uint8List plainBytes,
    String passphrase, {
    int iterations = defaultIterations,
  }) async {
    if (passphrase.isEmpty) {
      throw const BackupCryptoException('加密口令不能为空');
    }
    if (iterations < 10000 || iterations > 2000000) {
      throw const BackupCryptoException('加密参数超出安全范围');
    }
    return Isolate.run(() => _encryptSync(plainBytes, passphrase, iterations));
  }

  /// 使用用户口令解密并校验认证标签；口令错误或密文被篡改时抛出 [BackupCryptoException]。
  static Future<Uint8List> decrypt(
    Uint8List envelopeBytes,
    String passphrase,
  ) async {
    if (passphrase.isEmpty) {
      throw const BackupCryptoException('请输入备份加密口令');
    }
    return Isolate.run(() => _decryptSync(envelopeBytes, passphrase));
  }

  static Future<Uint8List> _encryptSync(
    Uint8List plainBytes,
    String passphrase,
    int iterations,
  ) async {
    final rng = Random.secure();
    final salt = Uint8List.fromList(List<int>.generate(saltLength, (_) => rng.nextInt(256)));
    final nonce = Uint8List.fromList(List<int>.generate(nonceLength, (_) => rng.nextInt(256)));
    final secretKey = await _deriveKey(passphrase, salt, iterations);

    final aesGcm = AesGcm.with256bits();
    final secretBox = await aesGcm.encrypt(
      plainBytes,
      secretKey: secretKey,
      nonce: nonce,
    );

    final envelope = <String, dynamic>{
      'format': formatId,
      'version': currentVersion,
      'kdf': kdfName,
      'iterations': iterations,
      'salt': base64Encode(salt),
      'cipher': cipherName,
      'nonce': base64Encode(nonce),
      'mac': base64Encode(secretBox.mac.bytes),
      'ciphertext': base64Encode(secretBox.cipherText),
    };
    return Uint8List.fromList(utf8.encode(jsonEncode(envelope)));
  }

  static Future<Uint8List> _decryptSync(
    Uint8List envelopeBytes,
    String passphrase,
  ) async {
    final Map<String, dynamic> map;
    try {
      final decoded = jsonDecode(utf8.decode(envelopeBytes));
      if (decoded is! Map<String, dynamic>) {
        throw const BackupCryptoException('加密备份格式无效');
      }
      map = decoded;
    } on BackupCryptoException {
      rethrow;
    } catch (_) {
      throw const BackupCryptoException('加密备份文件已损坏');
    }

    if (map['format'] != formatId || map['version'] != currentVersion) {
      throw const BackupCryptoException('不支持的加密备份版本');
    }
    if (map['kdf'] != kdfName || map['cipher'] != cipherName) {
      throw const BackupCryptoException('不支持的加密算法参数');
    }

    final iterations = map['iterations'];
    if (iterations is! int || iterations < 10000 || iterations > 2000000) {
      throw const BackupCryptoException('加密参数超出安全范围');
    }

    try {
      final salt = base64Decode(map['salt'] as String);
      final nonce = base64Decode(map['nonce'] as String);
      final macBytes = base64Decode(map['mac'] as String);
      final cipherText = base64Decode(map['ciphertext'] as String);
      if (salt.length != saltLength || nonce.length != nonceLength || macBytes.length != 16) {
        throw const BackupCryptoException('加密备份参数长度无效');
      }

      final secretKey = await _deriveKey(passphrase, salt, iterations);
      final aesGcm = AesGcm.with256bits();
      final clear = await aesGcm.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes)),
        secretKey: secretKey,
      );
      return Uint8List.fromList(clear);
    } on SecretBoxAuthenticationError {
      throw const BackupCryptoException('解密口令错误或云端备份已被篡改');
    } on BackupCryptoException {
      rethrow;
    } catch (_) {
      throw const BackupCryptoException('解密备份失败，请检查文件完整性');
    }
  }

  static Future<SecretKey> _deriveKey(
    String passphrase,
    List<int> salt,
    int iterations,
  ) {
    final kdf = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    );
    return kdf.deriveKeyFromPassword(
      password: passphrase,
      nonce: salt,
    );
  }
}
