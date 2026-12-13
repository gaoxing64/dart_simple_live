// 「播放器布局」入口页的回归：场景切换、作用域、预览和素材编辑都在同一页。
// 四个场景默认共享一份通用布局，只有显式「为此场景单独设置」才 fork 出例外。
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';
import 'package:simple_live_app/modules/live_room/player/player_layout.dart';
import 'package:simple_live_app/modules/settings/player_layout_settings_page.dart';
import 'package:simple_live_app/services/local_storage_service.dart';

class _FakeStorage extends LocalStorageService {
  final Map<dynamic, dynamic> values = {};

  @override
  T getValue<T>(dynamic key, T defaultValue) => values.containsKey(key) ? values[key] as T : defaultValue;

  @override
  Future setValue<T>(dynamic key, T value) async {
    values[key] = value;
  }
}

class _FakeSettings extends AppSettingsController {
  @override
  // ignore: must_call_super
  Future<void> onInit() async {}
}

void main() {
  late _FakeSettings settings;

  setUp(() {
    Get.testMode = true;
    Get.put<LocalStorageService>(_FakeStorage());
    settings = _FakeSettings();
    Get.put<AppSettingsController>(settings);
  });
  tearDown(Get.reset);

  Future<void> pumpPage(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const GetMaterialApp(home: PlayerLayoutSettingsPage()),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('入口直接是一站式页面：场景、作用域、预览、素材同页', (tester) async {
    await pumpPage(tester);

    expect(find.text("播放器布局"), findsOneWidget);
    for (final host in kPlayerLayoutHostOrder) {
      expect(
        find.byKey(ValueKey("player-layout-scene-${host.name}")),
        findsOneWidget,
        reason: '$host 的场景切换不在同一页',
      );
    }
    expect(
      find.byKey(const ValueKey("player-layout-scope")),
      findsOneWidget,
    );
    expect(
      find.text("通用布局：在这里的改动同步到全部四个场景"),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey("player-layout-mock-windowed")),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey("player-layout-palette-copyUrl")),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey("player-layout-trash")), findsOneWidget);

    // 旧设置页的宿主卡片/编辑入口不再出现。
    expect(
      find.byKey(const ValueKey("player-layout-card-windowed")),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey("player-layout-edit-windowed")),
      findsNothing,
    );
  });

  testWidgets('通用布局：改一处，四个场景同时生效', (tester) async {
    await pumpPage(tester);

    await tester.tap(
      find.byKey(const ValueKey("player-layout-palette-copyUrl")),
    );
    await tester.pumpAndSettle();

    expect(settings.playerLayoutBase.value, isNotNull);
    expect(settings.playerLayoutScenes.value, isEmpty);
    for (final host in kPlayerLayoutHostOrder) {
      expect(
        settings.playerLayoutSlot(host, PlayerLayoutSlot.barLeft),
        contains(PlayerActionId.copyUrl),
        reason: '$host 应共享同一份通用布局',
      );
    }
  });

  testWidgets('单独设置后只改这个场景，恢复通用后重新共享', (tester) async {
    await pumpPage(tester);

    await tester.tap(
      find.byKey(const ValueKey("player-layout-palette-copyUrl")),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("player-layout-scope")));
    await tester.pumpAndSettle();

    expect(settings.playerLayoutIsScoped(PlayerHost.windowed), isTrue);
    expect(
      find.text("「窗口化」单独设置中，改动只影响这个场景"),
      findsOneWidget,
    );

    // 另一个场景仍写通用布局；已 fork 的窗口化不受影响。
    settings.setPlayerLayoutSlot(
      PlayerHost.fullscreen,
      PlayerLayoutSlot.barLeft,
      [PlayerActionId.refresh],
    );
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barLeft),
      contains(PlayerActionId.copyUrl),
    );
    expect(
      settings.playerLayoutSlot(PlayerHost.fullscreen, PlayerLayoutSlot.barLeft),
      [PlayerActionId.refresh],
    );

    // 恢复通用会先确认；确认后窗口化重新读通用布局。
    await tester.tap(find.byKey(const ValueKey("player-layout-scope")));
    await tester.pumpAndSettle();
    expect(find.text("恢复通用布局？"), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey("player-layout-scope-confirm")),
    );
    await tester.pumpAndSettle();

    expect(settings.playerLayoutIsScoped(PlayerHost.windowed), isFalse);
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barLeft),
      [PlayerActionId.refresh],
    );
  });

  testWidgets('全部恢复默认清空通用布局与所有场景例外', (tester) async {
    await pumpPage(tester);

    await tester.tap(
      find.byKey(const ValueKey("player-layout-palette-copyUrl")),
    );
    await tester.pumpAndSettle();
    expect(settings.playerLayoutBase.value, isNotNull);

    await tester.tap(find.byKey(const ValueKey("player-layout-scope")));
    await tester.pumpAndSettle();
    expect(settings.playerLayoutScenes.value, isNotEmpty);

    await tester.tap(
      find.byKey(const ValueKey("player-layout-reset-all")),
    );
    await tester.pumpAndSettle();

    expect(settings.playerLayoutBase.value, isNull);
    expect(settings.playerLayoutScenes.value, isEmpty);
    expect(settings.hasCustomPlayerLayout, isFalse);
    // 回到默认布局，未放置的素材重新出现。
    expect(
      find.byKey(const ValueKey("player-layout-palette-copyUrl")),
      findsOneWidget,
    );
  });
}
