import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/services/local_storage_service.dart';

class _TestSettingsController extends AppSettingsController {
  @override
  Future<void> initDataPath() async {}
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('slive_danmu_format_color_settings');
    Hive.init(tempDir.path);
  });

  setUp(() async {
    Get.testMode = true;
    final storage = Get.put(LocalStorageService());
    await storage.init();
    await storage.removeValue(LocalStorageService.kDanmuFormatColorEnable);
    Get.put<AppSettingsController>(_TestSettingsController());
  });

  tearDown(() {
    Get.reset();
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test('缺少存储值时默认关闭', () {
    expect(Get.find<AppSettingsController>().danmuFormatColorEnable.value, isFalse);
  });

  test('开启后持久化，关闭后也能恢复', () async {
    final controller = Get.find<AppSettingsController>();
    controller.setDanmuFormatColorEnable(true);
    await LocalStorageService.instance.flush();

    expect(
      LocalStorageService.instance.getValue(
        LocalStorageService.kDanmuFormatColorEnable,
        false,
      ),
      isTrue,
    );

    Get.delete<AppSettingsController>();
    final restored = Get.put<AppSettingsController>(_TestSettingsController());
    expect(restored.danmuFormatColorEnable.value, isTrue);

    restored.setDanmuFormatColorEnable(false);
    await LocalStorageService.instance.flush();
    Get.delete<AppSettingsController>();
    final disabled = Get.put<AppSettingsController>(_TestSettingsController());
    expect(disabled.danmuFormatColorEnable.value, isFalse);
  });
}
