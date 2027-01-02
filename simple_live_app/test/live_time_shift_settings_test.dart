import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:flutter/widgets.dart';
import 'support/prism_test_app.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/settings/play_settings_page.dart';
import 'package:simple_live_app/services/local_storage_service.dart';

import 'support/test_app_settings.dart';

class _UiSettingsController extends AppSettingsController {
  _UiSettingsController(this.directory);

  final Directory directory;

  @override
  Future<void> initDataPath() async {
    dbPath = directory.path;
  }

  @override
  void setTimeShiftEnabled(bool value) => timeShiftEnabled.value = value;

  @override
  void setTimeShiftSeconds(int value) {
    if (AppSettingsController.timeShiftDurations.contains(value)) timeShiftSeconds.value = value;
  }

  @override
  void setTimeShiftMiB(int value) {
    if (AppSettingsController.timeShiftBudgets.contains(value)) timeShiftMiB.value = value;
  }
}

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('live_time_shift');
    Hive.init(directory.path);
  });

  setUp(() async {
    Get.testMode = true;
    final storage = Get.put(LocalStorageService());
    await storage.init();
    await storage.removeValue(LocalStorageService.kTimeShiftEnabled);
    await storage.removeValue(LocalStorageService.kTimeShiftSeconds);
    await storage.removeValue(LocalStorageService.kTimeShiftMiB);
  });
  tearDown(() => Get.reset());

  test('时移默认关闭，设置重载后保留，副格不申请时移预算', () async {
    final settings = registerTestSettings(directory);
    expect(settings.timeShiftEnabled.value, isFalse);
    expect(settings.timeShiftSeconds.value, 60);
    expect(settings.timeShiftMiB.value, 64);
    settings.setTimeShiftEnabled(true);
    settings.setTimeShiftSeconds(120);
    settings.setTimeShiftMiB(128);
    await LocalStorageService.instance.flush();
    await Get.delete<AppSettingsController>();
    registerTestSettings(directory);
    final site = Sites.allSites.values.first;
    final main = LiveRoomController(pSite: site, pRoomId: '1');
    final tile = LiveRoomController(pSite: site, pRoomId: '2', isSecondaryTile: true);
    addTearDown(() {
      main.timeShift.dispose();
      tile.timeShift.dispose();
    });
    expect(main.timeShiftOptions, (seconds: 120, budgetMiB: 128));
    expect(tile.timeShiftOptions, isNull);
    expect(main.appliedTimeShift, isNull);
  });

  test('无效历史配置回退到默认值，写入非法档位保留当前选择', () async {
    final storage = LocalStorageService.instance;
    await storage.setValue(LocalStorageService.kTimeShiftSeconds, 999);
    await storage.setValue(LocalStorageService.kTimeShiftMiB, 1024);
    final settings = registerTestSettings(directory);
    expect(settings.timeShiftSeconds.value, 60);
    expect(settings.timeShiftMiB.value, 64);

    settings.setTimeShiftSeconds(180);
    settings.setTimeShiftMiB(32);
    settings.setTimeShiftSeconds(-1);
    settings.setTimeShiftMiB(0);
    await storage.flush();
    expect(settings.timeShiftSeconds.value, 180);
    expect(settings.timeShiftMiB.value, 32);
    expect(storage.getValue(LocalStorageService.kTimeShiftSeconds, 0), 180);
    expect(storage.getValue(LocalStorageService.kTimeShiftMiB, 0), 32);
  });

  testWidgets('直播间设置只在打开时移后展示时长和预算', (tester) async {
    Get.put<AppSettingsController>(_UiSettingsController(directory));
    await tester.pumpWidget(wrapPrismTestApp(const PlaySettingsPage()));
    expect(find.text('最大回看时长'), findsNothing);
    await tester.tap(find.text('直播时移'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('最大回看时长'), findsOneWidget);
    expect(find.text('时移缓存预算'), findsOneWidget);
  });
}
