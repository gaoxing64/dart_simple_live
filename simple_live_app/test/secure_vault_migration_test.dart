import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/models/db/account.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/services/migration_service.dart';
import 'package:simple_live_app/services/secure_vault_service.dart';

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
  late Directory tempDir;
  late _MemoryVaultStore memoryVault;

  setUp(() async {
    Get.reset();
    tempDir = await Directory.systemTemp.createTemp('golive_vault_test_');
    Hive.init(tempDir.path);
    if (!Hive.isAdapterRegistered(AccountAdapter().typeId)) {
      Hive.registerAdapter(AccountAdapter());
    }

    final localStorage = LocalStorageService();
    localStorage.settingsBox = await Hive.openBox('LocalStorage_test');
    Get.put(localStorage);

    final dbService = DBService();
    dbService.accountBox = await Hive.openBox<Account>('account_test');
    Get.put(dbService);

    memoryVault = _MemoryVaultStore();
    final vault = SecureVaultService()..initWithStore(memoryVault);
    Get.put(vault);
  });

  tearDown(() async {
    await Hive.close();
    Get.reset();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('migrates plaintext account credentials and legacy settings secrets into vault and strips boxes', () async {
    final settingsBox = LocalStorageService.instance.settingsBox;
    final accountBox = DBService.instance.accountBox;

    await accountBox.put(
      '0',
      Account(
        id: '0',
        siteId: Constant.kBiliBili,
        credential: jsonEncode({'cookie': 'SESSDATA=from-account-box'}),
        isActive: true,
        createdAt: 1,
        updatedAt: 2,
      ),
    );
    await accountBox.put(
      '1',
      Account(
        id: '1',
        siteId: Constant.kDouyu,
        credential: '',
        isActive: false,
        createdAt: 1,
        updatedAt: 2,
      ),
    );

    await settingsBox.put(LocalStorageService.kBilibiliCookie, 'SESSDATA=stale-legacy');
    await settingsBox.put(LocalStorageService.kDouyuCookie, 'acf_auth=douyu-secret');
    await settingsBox.put(LocalStorageService.kDouyuDyDid, 'did-123');
    await settingsBox.put(LocalStorageService.kDouyuLTP0, 'ltp0-secret');
    await settingsBox.put(LocalStorageService.kWebDAVUri, 'https://dav.example.com/dav/');
    await settingsBox.put(LocalStorageService.kWebDAVUser, 'alice');
    await settingsBox.put(LocalStorageService.kWebDAVPassword, 'webdav-pass');
    await settingsBox.put(LocalStorageService.kWebDAVDirectory, '/my_backup');
    await settingsBox.put(LocalStorageService.kThemeMode, 2);

    await MigrationService.migrateSensitiveDataToVault();

    final vault = SecureVaultService.instance;
    // Account box must no longer hold plaintext credentials
    expect(accountBox.get('0')!.credential, isEmpty);
    expect(accountBox.get('1')!.credential, isEmpty);
    // Existing account credential wins over stale legacy key
    expect(vault.getAccountCredential('0'), contains('from-account-box'));
    // Empty douyu account picks up migrated legacy cookie/dy_did/LTP0
    final douyuCred = jsonDecode(vault.getAccountCredential('1')) as Map<String, dynamic>;
    expect(douyuCred['cookie'], 'acf_auth=douyu-secret');
    expect(douyuCred['dy_did'], 'did-123');
    expect(douyuCred['LTP0'], 'ltp0-secret');
    // WebDAV credentials moved and removed from settingsBox
    final dav = vault.getWebDavCredentials();
    expect(dav.uri, 'https://dav.example.com/dav/');
    expect(dav.user, 'alice');
    expect(dav.password, 'webdav-pass');
    expect(dav.directory, '/my_backup');
    for (final key in [
      LocalStorageService.kBilibiliCookie,
      LocalStorageService.kDouyinCookie,
      LocalStorageService.kDouyuCookie,
      LocalStorageService.kDouyuDyDid,
      LocalStorageService.kDouyuLTP0,
      LocalStorageService.kWebDAVUri,
      LocalStorageService.kWebDAVUser,
      LocalStorageService.kWebDAVPassword,
    ]) {
      expect(settingsBox.containsKey(key), isFalse, reason: key);
    }
    // Non-sensitive setting remains untouched
    expect(settingsBox.get(LocalStorageService.kThemeMode), 2);
    expect(vault.getMigrationVersion(), MigrationService.currentVaultMigrationVersion);

    // Idempotent second run keeps vault intact
    await MigrationService.migrateSensitiveDataToVault();
    expect(vault.getAccountCredential('0'), contains('from-account-box'));
    expect(vault.getWebDavCredentials().password, 'webdav-pass');
  });
}
