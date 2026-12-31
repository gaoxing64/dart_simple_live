import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:path/path.dart' as p;
import 'package:simple_live_app/app/log.dart';

/// WebDAV 凭据快照（仅在内存中传递，严禁整对象写日志）。
class WebDavCredentials {
  final String uri;
  final String user;
  final String password;
  final String directory;

  const WebDavCredentials({
    this.uri = '',
    this.user = '',
    this.password = '',
    this.directory = '/golive_app',
  });

  bool get isEmpty => uri.isEmpty;
}

/// 代理认证凭据快照（仅在内存中传递，严禁整对象写日志）。
class ProxyCredentials {
  final String username;
  final String password;

  const ProxyCredentials({
    this.username = '',
    this.password = '',
  });

  bool get isEmpty => username.isEmpty && password.isEmpty;
}

/// 键值存储抽象，便于单元测试注入内存实现。
abstract class VaultStore {
  String? get(String key);
  Future<void> put(String key, String value);
  Future<void> delete(String key);
  Future<void> clear();
}

class _HiveVaultStore implements VaultStore {
  _HiveVaultStore(this._box);

  final Box<String> _box;

  @override
  String? get(String key) => _box.get(key);

  @override
  Future<void> put(String key, String value) => _box.put(key, value);

  @override
  Future<void> delete(String key) => _box.delete(key);

  @override
  Future<void> clear() => _box.clear();
}

/// 32 字节主密钥提供器：
/// - 常规模式优先使用系统钥匙串（Android Keystore / Apple Keychain / Windows Credential Manager / Linux libsecret）。
/// - 便携模式或系统钥匙串不可用（例如无 libsecret 的 Linux 桌面）时，无打扰自动降级至数据目录下的随机密钥文件（POSIX 尝试 0600 权限）。
abstract class VaultKeyProvider {
  Future<Uint8List> getOrCreateKey();
}

class DefaultVaultKeyProvider implements VaultKeyProvider {
  DefaultVaultKeyProvider({
    required this.storageDir,
    required this.isPortable,
    FlutterSecureStorage? secureStorage,
  }) : _secureStorage = secureStorage ?? const FlutterSecureStorage();

  static const String masterKeyName = 'golive_secure_vault_master_key_v1';
  static const String fallbackKeyFileName = '.vault.key';
  static const int keyLengthBytes = 32;

  final String storageDir;
  final bool isPortable;
  final FlutterSecureStorage _secureStorage;

  File get _fallbackKeyFile => File(p.join(storageDir, fallbackKeyFileName));

  @override
  Future<Uint8List> getOrCreateKey() async {
    if (isPortable) {
      return _readOrCreateFallbackKeyFile();
    }

    // 若历史上已落盘本地降级密钥文件，优先复用以免桌面环境变化后打不开已有密文库。
    final existingFileKey = await _tryReadFallbackKeyFile();
    if (existingFileKey != null) {
      return existingFileKey;
    }

    try {
      final raw = await _secureStorage.read(key: masterKeyName);
      if (raw != null && raw.isNotEmpty) {
        final decoded = _decodeKey(raw);
        if (decoded != null) {
          return decoded;
        }
      }
      final generated = _generateRandomKey();
      await _secureStorage.write(key: masterKeyName, value: base64Encode(generated));
      return generated;
    } catch (e) {
      Log.w('系统钥匙串不可用，已无感降级为本地随机密钥文件 (${e.runtimeType})');
      return _readOrCreateFallbackKeyFile();
    }
  }

  Future<Uint8List> _readOrCreateFallbackKeyFile() async {
    final existing = await _tryReadFallbackKeyFile();
    if (existing != null) {
      return existing;
    }
    final generated = _generateRandomKey();
    final dir = Directory(storageDir);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final tempFile = File('${_fallbackKeyFile.path}.tmp');
    await tempFile.writeAsString(base64Encode(generated), flush: true);
    await _restrictPosixPermissions(tempFile.path);
    await tempFile.rename(_fallbackKeyFile.path);
    await _restrictPosixPermissions(_fallbackKeyFile.path);
    return generated;
  }

  Future<Uint8List?> _tryReadFallbackKeyFile() async {
    try {
      if (!await _fallbackKeyFile.exists()) {
        return null;
      }
      final raw = (await _fallbackKeyFile.readAsString()).trim();
      return _decodeKey(raw);
    } catch (_) {
      return null;
    }
  }

  static Future<void> _restrictPosixPermissions(String path) async {
    if (Platform.isWindows) {
      return;
    }
    try {
      await Process.run('chmod', ['600', path]);
    } catch (_) {
      // chmod 失败不影响正常运行
    }
  }

  static Uint8List? _decodeKey(String raw) {
    try {
      final bytes = base64Decode(raw);
      return bytes.length == keyLengthBytes ? Uint8List.fromList(bytes) : null;
    } catch (_) {
      return null;
    }
  }

  static Uint8List _generateRandomKey() {
    final rng = Random.secure();
    return Uint8List.fromList(List<int>.generate(keyLengthBytes, (_) => rng.nextInt(256)));
  }
}

/// 敏感凭证加密库：存放账号 Cookie/Token、WebDAV 凭据及备份加密口令。
///
/// 主密钥本身仅 32 字节（避开 Windows Credential Manager 2560 字节单条上限），
/// 业务数据落在独立 `SecureVault` AES-256 加密 Hive Box 中。
class SecureVaultService extends GetxService {
  static SecureVaultService get instance => Get.find<SecureVaultService>();
  static SecureVaultService? get maybeInstance =>
      Get.isRegistered<SecureVaultService>() ? Get.find<SecureVaultService>() : null;

  static const String boxName = 'SecureVault';
  static const String _kAccountPrefix = 'account_cred:';
  static const String _kWebDavUri = 'webdav:uri';
  static const String _kWebDavUser = 'webdav:user';
  static const String _kWebDavPassword = 'webdav:password';
  static const String _kWebDavDirectory = 'webdav:directory';
  static const String _kBackupPassphrase = 'webdav:backup_passphrase';
  static const String _kProxyUsername = 'proxy:username';
  static const String _kProxyPassword = 'proxy:password';
  static const String _kMigrationVersion = 'meta:migration_version';

  late VaultStore _store;
  bool _initialized = false;

  bool get isUsingPortableFallback => _usingFallbackKey;
  bool _usingFallbackKey = false;

  Future<void> init({
    required String storageDir,
    required bool isPortable,
    VaultKeyProvider? keyProvider,
  }) async {
    if (_initialized) {
      return;
    }
    _usingFallbackKey = isPortable;
    final provider = keyProvider ??
        DefaultVaultKeyProvider(
          storageDir: storageDir,
          isPortable: isPortable,
        );
    final key = await provider.getOrCreateKey();
    final box = await Hive.openBox<String>(
      boxName,
      encryptionCipher: HiveAesCipher(key),
    );
    _store = _HiveVaultStore(box);
    _initialized = true;
    final fallbackFile = File(p.join(storageDir, DefaultVaultKeyProvider.fallbackKeyFileName));
    if (await fallbackFile.exists()) {
      _usingFallbackKey = true;
    }
  }

  /// 测试专用初始化入口。
  void initWithStore(VaultStore store) {
    _store = store;
    _initialized = true;
  }

  // -------------------- 账号凭证 --------------------

  String getAccountCredential(String accountId) {
    if (!_initialized) {
      return '';
    }
    return _store.get('$_kAccountPrefix$accountId') ?? '';
  }

  Future<void> setAccountCredential(String accountId, String credential) async {
    if (!_initialized) {
      return;
    }
    if (credential.isEmpty) {
      await _store.delete('$_kAccountPrefix$accountId');
    } else {
      await _store.put('$_kAccountPrefix$accountId', credential);
    }
  }

  Future<void> deleteAccountCredential(String accountId) async {
    if (!_initialized) {
      return;
    }
    await _store.delete('$_kAccountPrefix$accountId');
  }

  // -------------------- WebDAV 凭据 --------------------

  WebDavCredentials getWebDavCredentials() {
    if (!_initialized) {
      return const WebDavCredentials();
    }
    return WebDavCredentials(
      uri: _store.get(_kWebDavUri) ?? '',
      user: _store.get(_kWebDavUser) ?? '',
      password: _store.get(_kWebDavPassword) ?? '',
      directory: _store.get(_kWebDavDirectory) ?? '/golive_app',
    );
  }

  Future<void> setWebDavCredentials({
    required String uri,
    required String user,
    required String password,
    String? directory,
  }) async {
    if (!_initialized) {
      return;
    }
    await _store.put(_kWebDavUri, uri);
    await _store.put(_kWebDavUser, user);
    await _store.put(_kWebDavPassword, password);
    if (directory != null && directory.isNotEmpty) {
      await _store.put(_kWebDavDirectory, directory);
    }
  }

  Future<void> setWebDavDirectory(String directory) async {
    if (!_initialized) {
      return;
    }
    await _store.put(_kWebDavDirectory, directory);
  }

  Future<void> clearWebDavCredentials() async {
    if (!_initialized) {
      return;
    }
    await _store.delete(_kWebDavUri);
    await _store.delete(_kWebDavUser);
    await _store.delete(_kWebDavPassword);
  }

  // -------------------- WebDAV 加密备份口令 --------------------

  String getBackupPassphrase() {
    if (!_initialized) {
      return '';
    }
    return _store.get(_kBackupPassphrase) ?? '';
  }

  bool hasBackupPassphrase() => getBackupPassphrase().isNotEmpty;

  Future<void> setBackupPassphrase(String passphrase) async {
    if (!_initialized) {
      return;
    }
    if (passphrase.isEmpty) {
      await _store.delete(_kBackupPassphrase);
    } else {
      await _store.put(_kBackupPassphrase, passphrase);
    }
  }

  Future<void> clearBackupPassphrase() async {
    if (!_initialized) {
      return;
    }
    await _store.delete(_kBackupPassphrase);
  }

  // -------------------- 网络代理凭据 --------------------

  ProxyCredentials getProxyCredentials() {
    if (!_initialized) {
      return const ProxyCredentials();
    }
    return ProxyCredentials(
      username: _store.get(_kProxyUsername) ?? '',
      password: _store.get(_kProxyPassword) ?? '',
    );
  }

  Future<void> setProxyCredentials({
    required String username,
    required String password,
  }) async {
    if (!_initialized) {
      return;
    }
    if (username.isEmpty) {
      await _store.delete(_kProxyUsername);
    } else {
      await _store.put(_kProxyUsername, username);
    }
    if (password.isEmpty) {
      await _store.delete(_kProxyPassword);
    } else {
      await _store.put(_kProxyPassword, password);
    }
  }

  Future<void> clearProxyCredentials() async {
    if (!_initialized) {
      return;
    }
    await _store.delete(_kProxyUsername);
    await _store.delete(_kProxyPassword);
  }

  // -------------------- 迁移元数据 --------------------

  int getMigrationVersion() {
    if (!_initialized) {
      return 0;
    }
    return int.tryParse(_store.get(_kMigrationVersion) ?? '') ?? 0;
  }

  Future<void> setMigrationVersion(int version) async {
    if (!_initialized) {
      return;
    }
    await _store.put(_kMigrationVersion, version.toString());
  }

  Future<void> clearAll() async {
    if (!_initialized) {
      return;
    }
    await _store.clear();
  }
}
