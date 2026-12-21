import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';
import 'package:simple_live_app/modules/live_room/player/player_layout.dart';
import 'package:simple_live_app/modules/live_room/player/player_layout_editor_session.dart';
import 'package:simple_live_app/services/local_storage_service.dart';

import 'support/test_app_settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('旧版多开配置经 Hive 读取、编辑和重新初始化后保持按钮顺序和隐藏状态', () async {
    final directory = await Directory.systemTemp.createTemp('golive_osd_');
    Hive.init(directory.path);
    Get.testMode = true;
    addTearDown(() async {
      Get.reset();
      await Hive.close();
      await directory.delete(recursive: true);
    });
    final storage = Get.put(LocalStorageService());
    await storage.init();
    const old = '{"exceptions":{"tile":{"barRight":["volume","closeTile","more"]}}}';
    await storage.setValue(LocalStorageService.kPlayerLayout, old);
    final settings = registerTestSettings(directory);
    final editor =
        PlayerLayoutEditorSession(settings.playerLayoutSnapshot, PlayerHost.tile, touch: false, canSmallWindow: true);
    expect(editor.slotOf(PlayerActionId.back), PlayerLayoutSlot.topLeft);
    expect(editor.slotOf(PlayerActionId.more), PlayerLayoutSlot.topRight);
    editor.remove(PlayerActionId.back);
    editor.place(PlayerActionId.refresh, PlayerLayoutSlot.barRight, index: 0);
    expect(storage.getValue(LocalStorageService.kPlayerLayout, ''), old);
    await settings.commitPlayerLayout(editor.draft);
    await storage.flush();
    Get.delete<AppSettingsController>();
    final restored = registerTestSettings(directory);
    final layout = restored.playerLayoutFor(PlayerHost.tile);
    expect(layout[PlayerLayoutSlot.topLeft], isEmpty);
    expect(layout[PlayerLayoutSlot.barRight], [PlayerActionId.refresh, PlayerActionId.volume]);
    expect(layout[PlayerLayoutSlot.topRight], [PlayerActionId.more]);
  });

  test('提交边界拒绝不可用与错位控件，并深拷贝状态', () async {
    final directory = await Directory.systemTemp.createTemp('golive_osd_normalize_');
    Hive.init(directory.path);
    Get.testMode = true;
    addTearDown(() async {
      Get.reset();
      await Hive.close();
      await directory.delete(recursive: true);
    });
    await Get.put(LocalStorageService()).init();
    final settings = registerTestSettings(directory);
    final mutable = <PlayerActionId>[
      PlayerActionId.screenshot,
      PlayerActionId.title,
    ];
    final state = PlayerLayoutState(base: {
      PlayerLayoutSlot.barLeft: mutable,
      PlayerLayoutSlot.topRight: [PlayerActionId.screenshot],
    });
    await settings.commitPlayerLayout(state);
    mutable.clear();
    expect(settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barLeft), isEmpty);
    expect(
        settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.topRight), contains(PlayerActionId.screenshot));
    expect(
      settings.playerLayoutSlot(PlayerHost.fullscreen, PlayerLayoutSlot.topRight),
      contains(PlayerActionId.screenshot),
    );
  });

  test('系统播放 HUD 占用的动作不会进入自定义素材列表', () {
    final session = PlayerLayoutEditorSession(
      const PlayerLayoutState(),
      PlayerHost.fullscreen,
      touch: true,
      canSmallWindow: true,
      hiddenActions: const {PlayerActionId.playPause},
    );
    expect(session.available, isNot(contains(PlayerActionId.playPause)));
    expect(session.available, contains(PlayerActionId.refresh));
  });
}
