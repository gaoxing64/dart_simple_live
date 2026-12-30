import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/models/common/duration_2_str_utils.dart';
import 'package:simple_live_app/models/db/account.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/services/platform_service.dart';
import 'package:simple_live_app/services/secure_vault_service.dart';

class MigrationService {
  static const int currentVaultMigrationVersion = 1;

  /// 将Hive数据迁移到Application Support
  static Future migrateData() async {
    if (Platform.isAndroid || Platform.isIOS) {
      return;
    }
    var hiveFileList = [
      "followuser",
      //旧版本写错成hostiry了
      "hostiry",
      "followusertag",
      "localstorage",
      "danmushield",
    ];
    try {
      var newDir = await getApplicationSupportDirectory();
      var hiveFile = File(p.join(newDir.path, "followuser.hive"));
      if (await hiveFile.exists()) {
        return;
      }

      var oldDir = await getApplicationDocumentsDirectory();
      for (var element in hiveFileList) {
        var oldFile = File(p.join(oldDir.path, "$element.hive"));
        if (await oldFile.exists()) {
          var fileName = "$element.hive";
          if (element == "hostiry") {
            fileName = "history.hive";
          }
          await oldFile.copy(p.join(newDir.path, fileName));
          await oldFile.delete();
        }
        var lockFile = File(p.join(oldDir.path, "$element.lock"));
        if (await lockFile.exists()) {
          await lockFile.delete();
        }
      }
    } catch (e) {
      Log.logPrint(e);
    }
  }

  /// 数据迁移根据版本：from 1.7.8
  static Future<void> migrateDataByVersion() async {
    int curAppVer = Utils.parseVersion(Utils.packageInfo.version);
    int curDBVer = LocalStorageService.instance.getValue(LocalStorageService.kHiveDbVer, 10708);
    Log.i("curDBVer: $curDBVer, curAppVer: $curAppVer");
    if (curDBVer <= 10708) {
      LocalStorageService.instance.settingsBox.delete(LocalStorageService.kWebDAVLastUploadTime);
      LocalStorageService.instance.settingsBox.delete(LocalStorageService.kWebDAVLastRecoverTime);
    }
    if (curDBVer <= 10805) {
      await FollowService.instance.followUserAllDataCheck();
    }

    if (curDBVer <= 10807) {
      var followList = DBService.instance.followBox.values.toList();
      for (FollowUser follow in followList) {
        follow.watchDurationSec = follow.watchDuration!.toDuration().inSeconds;
        DBService.instance.addFollow(follow);
      }
    }
    if (curDBVer <= 10809) {
      var followList = DBService.instance.followBox.values.toList();
      var now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      for (FollowUser follow in followList) {
        if (follow.lastWatchTime == 0) {
          follow.lastWatchTime = now;
          DBService.instance.addFollow(follow);
        }
      }
      Log.i("Migration: initialized lastWatchTime for ${followList.length} follows");
    }

    // 初始化默认账号行（凭证不再写入明文 accountBox）
    if (curDBVer <= 10815) {
      var curTime = DateTime.now().millisecondsSinceEpoch;
      var accountList = DBService.instance.getAllAccounts();
      var existingSiteIds = accountList.map((e) => e.siteId).toSet();

      final defaults = [
        Account(
          id: '0',
          siteId: Constant.kBiliBili,
          credential: '',
          isActive: false,
          supportCookieLogin: true,
          supportQRLogin: true,
          supportWebLogin: true,
          createdAt: curTime,
          updatedAt: curTime,
        ),
        Account(
          id: '1',
          siteId: Constant.kDouyu,
          credential: '',
          isActive: false,
          supportCookieLogin: true,
          supportQRLogin: true,
          createdAt: curTime,
          updatedAt: curTime,
        ),
        Account(
          id: '2',
          siteId: Constant.kDouyin,
          credential: '',
          isActive: false,
          supportCookieLogin: true,
          supportQRLogin: true,
          createdAt: curTime,
          updatedAt: curTime,
        ),
      ];

      for (final ac in defaults) {
        if (!existingSiteIds.contains(ac.siteId)) {
          await DBService.instance.addAccount(ac);
        }
      }
    }

    await migrateSensitiveDataToVault();

    LocalStorageService.instance.settingsBox.put(LocalStorageService.kHiveDbVer, curAppVer);
  }

  /// 将旧版明文存储的 Cookie / WebDAV 凭据迁移至 `SecureVaultService`，并清空+压缩明文 Box。
  ///
  /// 该函数幂等：即便用户通过旧版备份恢复带回了明文键，下次执行仍会迁入加密库并清除明文。
  static Future<void> migrateSensitiveDataToVault() async {
    final vault = SecureVaultService.maybeInstance;
    if (vault == null) {
      return;
    }
    final settingsBox = LocalStorageService.instance.settingsBox;
    final accountBox = DBService.instance.accountBox;
    var settingsMutated = false;
    var accountMutated = false;

    // 1. 迁移 accountBox 中遗留的明文 credential
    final accounts = accountBox.values.toList();
    for (final account in accounts) {
      if (account.credential.isNotEmpty) {
        if (vault.getAccountCredential(account.id).isEmpty) {
          await vault.setAccountCredential(account.id, account.credential);
        }
        await DBService.instance.addAccount(account);
        accountMutated = true;
      }
    }

    // 2. 迁移并删除 settingsBox 中遗留的旧版站点 Cookie
    final legacySiteCredentials = <String, String>{
      Constant.kBiliBili: _encodeIfAny({
        'cookie': _readLegacyString(settingsBox.get(LocalStorageService.kBilibiliCookie)),
      }),
      Constant.kDouyu: _encodeIfAny({
        'cookie': _readLegacyString(settingsBox.get(LocalStorageService.kDouyuCookie)),
        'dy_did': _readLegacyString(settingsBox.get(LocalStorageService.kDouyuDyDid)),
        'LTP0': _readLegacyString(settingsBox.get(LocalStorageService.kDouyuLTP0)),
      }),
      Constant.kDouyin: _encodeIfAny({
        'cookie': _readLegacyString(settingsBox.get(LocalStorageService.kDouyinCookie)),
      }),
    };

    const legacySiteKeyMap = <String, List<String>>{
      Constant.kBiliBili: [LocalStorageService.kBilibiliCookie],
      Constant.kDouyin: [LocalStorageService.kDouyinCookie],
      Constant.kDouyu: [
        LocalStorageService.kDouyuCookie,
        LocalStorageService.kDouyuDyDid,
        LocalStorageService.kDouyuLTP0,
      ],
    };
    final legacyKeysToDelete = <String>[];
    for (final entry in legacySiteCredentials.entries) {
      if (entry.value.isEmpty) {
        legacyKeysToDelete.addAll(legacySiteKeyMap[entry.key] ?? const []);
        continue;
      }
      final account = accounts.where((a) => a.siteId == entry.key).firstOrNull;
      if (account == null) {
        // 缺少对应账号行时不删除遗留凭据，避免静默丢失登录态。
        continue;
      }
      final existing = vault.getAccountCredential(account.id);
      if (!PlatformService.hasConfiguredCookie(existing)) {
        await vault.setAccountCredential(account.id, entry.value);
        if (!PlatformService.hasConfiguredCookie(vault.getAccountCredential(account.id))) {
          continue;
        }
      }
      legacyKeysToDelete.addAll(legacySiteKeyMap[entry.key] ?? const []);
    }
    for (final key in legacyKeysToDelete) {
      if (settingsBox.containsKey(key)) {
        await settingsBox.delete(key);
        settingsMutated = true;
      }
    }

    // 3. 迁移并删除 settingsBox 中的 WebDAV 凭据（确认写入 vault 后再删）
    final legacyUri = _readLegacyString(settingsBox.get(LocalStorageService.kWebDAVUri));
    final legacyUser = _readLegacyString(settingsBox.get(LocalStorageService.kWebDAVUser));
    final legacyPassword = _readLegacyString(settingsBox.get(LocalStorageService.kWebDAVPassword));
    final legacyDir = _readLegacyString(settingsBox.get(LocalStorageService.kWebDAVDirectory));
    var canDeleteWebDavLegacy = true;
    if (legacyUri.isNotEmpty || legacyUser.isNotEmpty || legacyPassword.isNotEmpty) {
      if (vault.getWebDavCredentials().isEmpty) {
        await vault.setWebDavCredentials(
          uri: legacyUri,
          user: legacyUser,
          password: legacyPassword,
          directory: legacyDir.isNotEmpty ? legacyDir : '/golive_app',
        );
        canDeleteWebDavLegacy = vault.getWebDavCredentials().isNotEmpty;
      }
    }
    const webDavSecretKeys = [
      LocalStorageService.kWebDAVUri,
      LocalStorageService.kWebDAVUser,
      LocalStorageService.kWebDAVPassword,
    ];
    if (canDeleteWebDavLegacy) {
      for (final key in webDavSecretKeys) {
        if (settingsBox.containsKey(key)) {
          await settingsBox.delete(key);
          settingsMutated = true;
        }
      }
    }

    // 4. 压缩 Hive 文件，避免追加写尾部残留已删除的明文字节。
    if (settingsMutated) {
      await settingsBox.compact();
    }
    if (accountMutated) {
      await accountBox.compact();
    }
    if (vault.getMigrationVersion() < currentVaultMigrationVersion) {
      await vault.setMigrationVersion(currentVaultMigrationVersion);
    }
  }

  static String _readLegacyString(dynamic value) => value is String ? value : '';

  static String _encodeIfAny(Map<String, String> values) {
    final hasNonEmpty = values.values.any((v) => v.isNotEmpty);
    return hasNonEmpty ? jsonEncode(values) : '';
  }
}
