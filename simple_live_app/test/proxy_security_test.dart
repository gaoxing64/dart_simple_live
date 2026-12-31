import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/services/secure_vault_service.dart';
import 'package:simple_live_app/services/settings_export_policy.dart';

class _MemoryVaultStore implements VaultStore {
  final Map<String, String> data = {};

  @override
  Future<void> clear() async => data.clear();

  @override
  Future<void> delete(String key) async => data.remove(key);

  @override
  String? get(String key) => data[key];

  @override
  Future<void> put(String key, String value) async => data[key] = value;
}

void main() {
  test('SettingsExportPolicy excludes all proxy configuration keys', () {
    for (final key in [
      LocalStorageService.kProxyMode,
      LocalStorageService.kProxyType,
      LocalStorageService.kProxyHost,
      LocalStorageService.kProxyPort,
      LocalStorageService.kProxyBypass,
    ]) {
      expect(SettingsExportPolicy.isAllowedKey(key), isFalse, reason: '$key must not be exported');
    }
  });

  test('SecureVaultService stores, reads and clears proxy credentials', () async {
    final vault = SecureVaultService();
    final store = _MemoryVaultStore();
    vault.initWithStore(store);

    expect(vault.getProxyCredentials().isEmpty, isTrue);
    await vault.setProxyCredentials(username: 'alice', password: 'secret-password');
    final creds = vault.getProxyCredentials();
    expect(creds.username, 'alice');
    expect(creds.password, 'secret-password');

    await vault.clearProxyCredentials();
    expect(vault.getProxyCredentials().isEmpty, isTrue);
  });

  test('LogSanitizer redacts socks5 credentials and proxy fields', () {
    final text = 'connect failed via socks5://alice:topsecret@127.0.0.1:1080 and socks5h://bob:pwd2@proxy.test:1081';
    final safe = LogSanitizer.redactText(text);
    expect(safe.contains('topsecret'), isFalse);
    expect(safe.contains('pwd2'), isFalse);
    expect(safe.contains('REDACTED@127.0.0.1:1080'), isTrue);
    expect(safe.contains('REDACTED@proxy.test:1081'), isTrue);

    final redactedMap = LogSanitizer.redactJsonValue({
      'proxyUser': 'alice',
      'proxy_password': 'secret',
      'proxyAuth': 'Basic abc',
      'mode': 'custom',
    }) as Map<String, dynamic>;
    expect(redactedMap['proxyUser'], LogSanitizer.redacted);
    expect(redactedMap['proxy_password'], LogSanitizer.redacted);
    expect(redactedMap['proxyAuth'], LogSanitizer.redacted);
    expect(redactedMap['mode'], 'custom');
  });
}
