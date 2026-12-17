import 'dart:io';

import 'package:get/get.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';

/// 保留真实的设置加载和持久化逻辑，使用测试 Hive 所在目录替代平台路径插件。
class _TestAppSettings extends AppSettingsController {
  _TestAppSettings(this.directory);

  final Directory directory;

  @override
  Future<void> initDataPath() async {
    dbPath = directory.path;
  }
}

AppSettingsController registerTestSettings(Directory directory) =>
    Get.put<AppSettingsController>(_TestAppSettings(directory));
