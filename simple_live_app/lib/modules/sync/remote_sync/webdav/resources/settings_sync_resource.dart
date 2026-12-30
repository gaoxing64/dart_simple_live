import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/interface/sync_resource.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/services/settings_export_policy.dart';

class SettingsSyncResource implements SyncResource<Map<String, dynamic>> {
  @override
  String get fileName => "Golive_Settings.json";

  @override
  Future<Map<String, dynamic>> loadLocal() async {
    // 严格按白名单导出，杜绝 WebDAV 地址/账号/密码与遗留旧 Cookie 进入云端备份。
    final settingList = SettingsExportPolicy.filterForExport(
      LocalStorageService.instance.settingsBox.toMap(),
    );
    return {
      LocalStorageService.kHiveDbVer: AppSettingsController.instance.dbVer,
      Platform.operatingSystem: settingList,
    };
  }

  @override
  Map<String, dynamic>? loadRemote(Archive archive) {
    final file = archive.findFile(fileName);
    if (file == null) return null;
    final jsonData = jsonDecode(utf8.decode(file.content));
    return jsonData['data'] as Map<String, dynamic>?;
  }

  @override
  Future<void> saveLocal(Map<String, dynamic> data) async {
    try {
      final platform = Platform.operatingSystem;
      final platformData = data[platform];
      if (platformData is Map) {
        final safeSettings = SettingsExportPolicy.filterForImport(platformData);
        for (final entry in safeSettings.entries) {
          await LocalStorageService.instance.setValue(entry.key, entry.value);
        }
      } else {
        Log.i("缺少$platform对应平台用户设置备份");
      }
      // 同步后直接更新内存态（不接受远端覆写 kHiveDbVer / kLogEnable / kFirebaseEnable / kWebDAV*）。
      await AppSettingsController.instance.onInit();
    } catch (e) {
      Log.e("同步用户设置失败：${LogSanitizer.sanitizeError(e)}", StackTrace.current);
    }
  }

  @override
  void saveRemote(Archive archive, Map<String, dynamic> data) {
    final bytes = utf8.encode(jsonEncode({'data': data}));
    archive.addFile(
      ArchiveFile(fileName, bytes.length, bytes),
    );
  }

  @override
  Map<String, dynamic> merge(Map<String, dynamic> local, Map<String, dynamic> remote) {
    final merged = <String, dynamic>{...local};
    for (final entry in remote.entries) {
      if (entry.key == LocalStorageService.kHiveDbVer) {
        merged[entry.key] = entry.value;
      } else if (entry.value is Map) {
        merged[entry.key] = SettingsExportPolicy.filterForImport(entry.value as Map);
      }
    }
    return merged;
  }
}
