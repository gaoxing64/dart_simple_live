// 可视化布局编辑器的交互回归：托盘拖入、跨区搬家、垃圾桶/× 移除、落点限制、
// 点击分区聚焦、关键项移除警告、通用布局与场景作用域。拖拽走窗口平台（测试 VM 是 Windows，编辑器用即时 Draggable）。
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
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

  Future<void> pumpEditor(
    WidgetTester tester,
    PlayerHost host, {
    Size size = const Size(1600, 1000),
  }) async {
    // 16:9 窗口在默认 800×600 下面太窄，底栏两簇会需要横向滚动；
    // 用桌面实际尺寸，拖放目标都在视口里。
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        home: PlayerLayoutSettingsPage(host: host),
        navigatorObservers: [FlutterSmartDialog.observer],
        builder: FlutterSmartDialog.init(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder paletteKey(PlayerActionId id) => find.byKey(ValueKey("player-layout-palette-${id.name}"));

  Finder insertTarget(PlayerLayoutSlot slot, int index) =>
      find.byKey(ValueKey("player-layout-insert-${slot.name}-$index"));

  Finder focusBlock(PlayerLayoutSlot slot) => find.byKey(ValueKey("player-layout-focus-windowed-${slot.name}"));

  Future<void> dragTo(WidgetTester tester, Finder from, Finder to) async {
    final start = tester.getCenter(from);
    final end = tester.getCenter(to);
    final gesture = await tester.startGesture(start);
    await tester.pump();
    await gesture.moveTo(Offset.lerp(start, end, 0.5)!);
    await tester.pump();
    await gesture.moveTo(end);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
  }

  testWidgets('托盘拖进底栏，跨区域搬家，拖进垃圾桶移除', (tester) async {
    await pumpEditor(tester, PlayerHost.windowed);

    // 托盘 → 左下角末尾。
    await dragTo(
      tester,
      paletteKey(PlayerActionId.copyUrl),
      focusBlock(PlayerLayoutSlot.barLeft),
    );
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barLeft),
      contains(PlayerActionId.copyUrl),
    );
    expect(paletteKey(PlayerActionId.copyUrl), findsNothing);

    // 左下 → 右下：同一份布局里挪位置，不会两处重复。
    await dragTo(
      tester,
      find.byKey(const ValueKey("player-layout-item-barLeft-copyUrl")),
      focusBlock(PlayerLayoutSlot.barRight),
    );
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barRight),
      contains(PlayerActionId.copyUrl),
    );
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barLeft),
      isNot(contains(PlayerActionId.copyUrl)),
    );

    // 拖到垃圾桶：从所有槽位消失，回到托盘。
    await dragTo(
      tester,
      find.byKey(const ValueKey("player-layout-item-barRight-copyUrl")),
      find.byKey(const ValueKey("player-layout-trash")),
    );
    for (final slot in playerLayoutSlotsFor(PlayerHost.windowed)) {
      expect(
        settings.playerLayoutSlot(PlayerHost.windowed, slot),
        isNot(contains(PlayerActionId.copyUrl)),
      );
    }
    expect(paletteKey(PlayerActionId.copyUrl), findsOneWidget);
  });

  testWidgets('画面里的项拖回素材面板任意位置即可移除', (tester) async {
    await pumpEditor(tester, PlayerHost.windowed);
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.topRight),
      contains(PlayerActionId.screenshot),
    );

    // 不用对准底部垃圾桶，拖到面板标题附近就当作放回素材。
    await dragTo(
      tester,
      find.byKey(const ValueKey("player-layout-item-topRight-screenshot")),
      find.text("控制项素材"),
    );

    for (final slot in playerLayoutSlotsFor(PlayerHost.windowed)) {
      expect(
        settings.playerLayoutSlot(PlayerHost.windowed, slot),
        isNot(contains(PlayerActionId.screenshot)),
      );
    }
    expect(paletteKey(PlayerActionId.screenshot), findsOneWidget);
  });

  testWidgets('× 直接移除；恢复默认清掉整份覆盖', (tester) async {
    await pumpEditor(tester, PlayerHost.windowed);

    await tester.tap(
      find.byKey(const ValueKey("player-layout-remove-topRight-screenshot")),
    );
    await tester.pumpAndSettle();
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.topRight),
      isNot(contains(PlayerActionId.screenshot)),
    );

    await tester.tap(find.byKey(const ValueKey("player-layout-reset")));
    await tester.pumpAndSettle();
    expect(
      settings.playerLayoutOverrideFor(PlayerHost.windowed),
      isNull,
    );
    expect(
      find.byKey(const ValueKey("player-layout-item-topRight-screenshot")),
      findsOneWidget,
    );
  });

  testWidgets('标题：默认全屏有、窗口化没有，可拖入左上角并移除', (tester) async {
    await pumpEditor(tester, PlayerHost.windowed);
    expect(
      find.byKey(const ValueKey("player-layout-item-topLeft-title")),
      findsNothing,
    );

    await dragTo(
      tester,
      paletteKey(PlayerActionId.title),
      find.byKey(const ValueKey("player-layout-focus-windowed-topLeft")),
    );
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.topLeft),
      [PlayerActionId.title],
    );
    expect(
      find.byKey(const ValueKey("player-layout-item-topLeft-title")),
      findsOneWidget,
    );
    // 1600 宽下预览窗只有 ~1250：自动收成图标 chip，只画 title 图标。
    expect(find.byIcon(Icons.title), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey("player-layout-remove-topLeft-title")),
    );
    await tester.pumpAndSettle();
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.topLeft),
      isEmpty,
    );
    // 空簇仍保留整块落点，但块内不再显示「拖到这里」之类的文字。
    expect(find.text("拖到这里"), findsNothing);
  });

  testWidgets('拖到聚焦块的空白处即追加到该簇', (tester) async {
    await pumpEditor(tester, PlayerHost.windowed);
    await dragTo(
      tester,
      paletteKey(PlayerActionId.copyUrl),
      find.byKey(const ValueKey("player-layout-focus-windowed-topRight")),
    );
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.topRight),
      contains(PlayerActionId.copyUrl),
    );
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barLeft),
      isNot(contains(PlayerActionId.copyUrl)),
    );
  });

  testWidgets('预览窗够宽时保留 chip 文字', (tester) async {
    // 兼容性回归：自动紧凑只看预览窗自身宽度，超大窗口下不能把文字也吃掉。
    await pumpEditor(
      tester,
      PlayerHost.fullscreen,
      size: const Size(2400, 1400),
    );
    expect(find.text("直播间标题 · 主播名"), findsOneWidget);
  });

  testWidgets('场景切换胶囊滑动过渡，落点与选中 tab 对齐', (tester) async {
    await pumpEditor(tester, PlayerHost.windowed);
    final indicator = find.byKey(
      const ValueKey("player-layout-scene-indicator"),
    );
    final windowedRect = tester.getRect(
      find.byKey(const ValueKey("player-layout-scene-windowed")),
    );
    final fullscreenRect = tester.getRect(
      find.byKey(const ValueKey("player-layout-scene-fullscreen")),
    );
    final before = tester.getRect(indicator);
    expect(before.left, closeTo(windowedRect.left, 1));

    await tester.tap(
      find.byKey(const ValueKey("player-layout-scene-fullscreen")),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final mid = tester.getRect(indicator);
    expect(mid.left, greaterThan(before.left));
    expect(mid.left, lessThan(fullscreenRect.left));

    await tester.pumpAndSettle();
    final after = tester.getRect(indicator);
    expect(after.left, closeTo(fullscreenRect.left, 1));
    expect(after.width, closeTo(fullscreenRect.width, 1));
  });

  testWidgets('标题只认左上角，普通项也不许进左上角', (tester) async {
    await pumpEditor(tester, PlayerHost.windowed);

    await dragTo(
      tester,
      paletteKey(PlayerActionId.title),
      focusBlock(PlayerLayoutSlot.barLeft),
    );
    for (final slot in playerLayoutSlotsFor(PlayerHost.windowed)) {
      expect(
        settings.playerLayoutSlot(PlayerHost.windowed, slot),
        isNot(contains(PlayerActionId.title)),
      );
    }

    await dragTo(
      tester,
      paletteKey(PlayerActionId.copyUrl),
      find.byKey(const ValueKey("player-layout-focus-windowed-topLeft")),
    );
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.topLeft),
      isEmpty,
    );
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barLeft),
      isNot(contains(PlayerActionId.copyUrl)),
    );
  });

  testWidgets('插入位：拖到某一项之前会插在那个位置', (tester) async {
    await pumpEditor(tester, PlayerHost.windowed);
    final before = settings.playerLayoutSlot(
      PlayerHost.windowed,
      PlayerLayoutSlot.barLeft,
    );

    await dragTo(
      tester,
      paletteKey(PlayerActionId.copyUrl),
      insertTarget(PlayerLayoutSlot.barLeft, 1),
    );
    final after = settings.playerLayoutSlot(
      PlayerHost.windowed,
      PlayerLayoutSlot.barLeft,
    );
    expect(after.length, before.length + 1);
    expect(after[1], PlayerActionId.copyUrl);
  });

  testWidgets('全屏默认左上角有标题；小窗没有左上区域也没有标题托盘项', (tester) async {
    await pumpEditor(tester, PlayerHost.fullscreen);
    expect(
      find.byKey(const ValueKey("player-layout-item-topLeft-title")),
      findsOneWidget,
    );

    Get.reset();
    Get.testMode = true;
    Get.put<LocalStorageService>(_FakeStorage());
    settings = _FakeSettings();
    Get.put<AppSettingsController>(settings);

    await pumpEditor(tester, PlayerHost.smallWindow);
    expect(
      find.byKey(const ValueKey("player-layout-focus-smallWindow-topLeft")),
      findsNothing,
    );
    expect(paletteKey(PlayerActionId.title), findsNothing);
  });

  testWidgets('宽屏画布与素材面板同高对齐，画布撑满剩余高度', (tester) async {
    await pumpEditor(tester, PlayerHost.windowed);
    final stage = tester.getRect(
      find.byKey(const ValueKey("player-layout-stage")),
    );
    final panel = tester.getRect(
      find.byKey(const ValueKey("player-layout-palette-return")),
    );
    final surface = tester.getRect(
      find.byKey(const ValueKey("player-layout-surface-windowed")),
    );
    expect(stage.top, closeTo(panel.top, 1));
    expect(stage.bottom, closeTo(panel.bottom, 1));
    expect(stage.height, greaterThan(600));
    // 预览在画布内贴顶，但留出画布自身的呼吸边距。
    expect(surface.top, greaterThan(stage.top));
    expect(surface.top - stage.top, lessThan(24));
  });

  testWidgets('极端高窗口自动切成上下结构，预览用满宽度', (tester) async {
    await pumpEditor(tester, PlayerHost.windowed, size: const Size(1200, 1200));
    final stage = tester.getRect(
      find.byKey(const ValueKey("player-layout-stage")),
    );
    final panel = tester.getRect(
      find.byKey(const ValueKey("player-layout-palette-return")),
    );
    expect(panel.top, greaterThan(stage.bottom));
    expect(stage.width, greaterThan(1000));
    expect(panel.bottom, greaterThan(1150));
  });

  testWidgets('模拟窗口保持 16:9，不再被拉成扁条', (tester) async {
    await pumpEditor(tester, PlayerHost.windowed);
    final rect = tester.getRect(
      find.byKey(const ValueKey("player-layout-surface-windowed")),
    );
    expect(rect.width / rect.height, closeTo(16 / 9, 0.01));
  });

  testWidgets('左上场景切换：窗口化 ↔ 全屏，标题跟着默认布局变', (tester) async {
    await pumpEditor(tester, PlayerHost.windowed);
    expect(
      find.byKey(const ValueKey("player-layout-mock-windowed")),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey("player-layout-item-topLeft-title")),
      findsNothing,
    );

    await tester.tap(
      find.byKey(const ValueKey("player-layout-scene-fullscreen")),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey("player-layout-mock-fullscreen")),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey("player-layout-item-topLeft-title")),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const ValueKey("player-layout-scene-windowed")),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey("player-layout-mock-windowed")),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey("player-layout-item-topLeft-title")),
      findsNothing,
    );
  });

  testWidgets('点击素材直接加到推荐分区，撤销后回到原布局', (tester) async {
    await pumpEditor(tester, PlayerHost.windowed);
    final before = settings.playerLayoutSlot(
      PlayerHost.windowed,
      PlayerLayoutSlot.barLeft,
    );

    await tester.tap(paletteKey(PlayerActionId.copyUrl));
    await tester.pumpAndSettle();
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barLeft),
      [...before, PlayerActionId.copyUrl],
    );
    expect(paletteKey(PlayerActionId.copyUrl), findsNothing);

    await tester.tap(find.byKey(const ValueKey("player-layout-undo")));
    await tester.pumpAndSettle();
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barLeft),
      before,
    );
    expect(paletteKey(PlayerActionId.copyUrl), findsOneWidget);
  });

  testWidgets('窄屏：素材面板折到窗口下方，垃圾桶仍在面板底部', (tester) async {
    await pumpEditor(
      tester,
      PlayerHost.windowed,
      size: const Size(700, 900),
    );
    expect(
      find.byKey(const ValueKey("player-layout-palette-copyUrl")),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey("player-layout-trash")), findsOneWidget);

    await tester.tap(paletteKey(PlayerActionId.copyUrl));
    await tester.pumpAndSettle();
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barLeft),
      contains(PlayerActionId.copyUrl),
    );
  });

  testWidgets('极小 PPI：chip 只留图标，添加与移除仍可用', (tester) async {
    // 高 PPI 手机的逻辑宽度约 360~430：带名称的 chip 会把 16:9 窗口的两簇
    // 撑出可视区，两端被裁掉。这一档只画图标。
    await pumpEditor(
      tester,
      PlayerHost.windowed,
      size: const Size(420, 900),
    );

    expect(find.text("刷新"), findsNothing);
    expect(find.text("直播间标题 · 主播名"), findsNothing);
    expect(find.text("复制链接"), findsNothing);
    expect(find.byIcon(Icons.refresh), findsWidgets);
    // × 与托盘入口都保留，操作没有被压缩掉。
    expect(
      find.byKey(const ValueKey("player-layout-remove-barLeft-playPause")),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey("player-layout-palette-copyUrl")),
      findsOneWidget,
    );

    await tester.tap(paletteKey(PlayerActionId.copyUrl));
    await tester.pumpAndSettle();
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barLeft),
      contains(PlayerActionId.copyUrl),
    );
  });

  testWidgets('点击分区聚焦：素材添加进聚焦区，再点同一块取消', (tester) async {
    await pumpEditor(tester, PlayerHost.windowed);
    final focusTopRight = find.byKey(
      const ValueKey("player-layout-focus-windowed-topRight"),
    );
    expect(focusTopRight, findsOneWidget);

    await tester.tap(focusTopRight);
    await tester.pumpAndSettle();
    expect(find.textContaining("已聚焦「右上角」"), findsOneWidget);

    await tester.tap(paletteKey(PlayerActionId.copyUrl));
    await tester.pumpAndSettle();
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.topRight),
      contains(PlayerActionId.copyUrl),
    );
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barLeft),
      isNot(contains(PlayerActionId.copyUrl)),
    );

    // 再点同一块取消聚焦；下一次点击回到推荐落点（左下角）。
    await tester.tap(focusTopRight);
    await tester.pumpAndSettle();
    expect(find.textContaining("已聚焦「右上角」"), findsNothing);
    await tester.tap(paletteKey(PlayerActionId.openApp));
    await tester.pumpAndSettle();
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barLeft),
      contains(PlayerActionId.openApp),
    );
  });

  testWidgets('聚焦左上角：普通素材不落位，标题可添加', (tester) async {
    await pumpEditor(tester, PlayerHost.windowed);
    await tester.tap(
      find.byKey(const ValueKey("player-layout-focus-windowed-topLeft")),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining("已聚焦「左上角」"), findsOneWidget);

    // 普通项在左上角不可用：只提示，不会悄悄落到推荐位置。
    await tester.tap(paletteKey(PlayerActionId.copyUrl));
    await tester.pumpAndSettle();
    for (final slot in playerLayoutSlotsFor(PlayerHost.windowed)) {
      expect(
        settings.playerLayoutSlot(PlayerHost.windowed, slot),
        isNot(contains(PlayerActionId.copyUrl)),
        reason: '$slot',
      );
    }
    expect(paletteKey(PlayerActionId.copyUrl), findsOneWidget);
    // 排干 SmartDialog 提示的计时器，否则测试结束时会报 pending timer。
    await tester.pump(const Duration(seconds: 3));

    // 标题是左上角的合法结构项。
    await tester.tap(paletteKey(PlayerActionId.title));
    await tester.pumpAndSettle();
    expect(
      settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.topLeft),
      [PlayerActionId.title],
    );
  });

  testWidgets('切换场景会清空聚焦；小窗只有左右两块', (tester) async {
    await pumpEditor(tester, PlayerHost.windowed);
    await tester.tap(
      find.byKey(const ValueKey("player-layout-focus-windowed-topRight")),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining("已聚焦「右上角」"), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey("player-layout-scene-fullscreen")),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining("已聚焦"), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey("player-layout-scene-smallWindow")),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey("player-layout-focus-smallWindow-barLeft")),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey("player-layout-focus-smallWindow-barRight")),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey("player-layout-focus-smallWindow-topLeft")),
      findsNothing,
    );
  });

  testWidgets('单独设置后编辑器仍可编辑，场景 tab 标出分叉', (tester) async {
    await pumpEditor(tester, PlayerHost.fullscreen);

    expect(find.byKey(const ValueKey("player-layout-scope")), findsOneWidget);
    expect(find.text("为此场景单独设置"), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey("player-layout-scope")));
    await tester.pumpAndSettle();

    expect(settings.playerLayoutIsScoped(PlayerHost.fullscreen), isTrue);
    expect(find.text("恢复通用"), findsOneWidget);
    // 不再有跟随只读态：素材、垃圾桶与聚焦块都还在。
    expect(
      find.byKey(const ValueKey("player-layout-palette-copyUrl")),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey("player-layout-trash")), findsOneWidget);
    expect(
      find.byKey(const ValueKey("player-layout-focus-fullscreen-topLeft")),
      findsOneWidget,
    );
  });

  testWidgets('恢复通用会先确认，取消保留场景例外', (tester) async {
    settings.setPlayerLayoutScope(PlayerHost.fullscreen, scoped: true);
    await pumpEditor(tester, PlayerHost.fullscreen);

    await tester.tap(find.byKey(const ValueKey("player-layout-scope")));
    await tester.pumpAndSettle();
    expect(find.text("恢复通用布局？"), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey("player-layout-scope-cancel")));
    await tester.pumpAndSettle();
    expect(settings.playerLayoutIsScoped(PlayerHost.fullscreen), isTrue);

    await tester.tap(find.byKey(const ValueKey("player-layout-scope")));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("player-layout-scope-confirm")));
    await tester.pumpAndSettle();
    expect(settings.playerLayoutIsScoped(PlayerHost.fullscreen), isFalse);
  });

  group('关键项移除警告', () {
    Future<void> tapRemove(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    testWidgets('全屏返回键：先确认，取消保留、确认才移除', (tester) async {
      await pumpEditor(tester, PlayerHost.fullscreen);
      const removeKey = "player-layout-remove-topLeft-back";

      await tapRemove(tester, removeKey);
      expect(find.text("移除「返回」？"), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey("player-layout-remove-cancel")),
      );
      await tester.pumpAndSettle();
      expect(
        settings.playerLayoutSlot(
          PlayerHost.fullscreen,
          PlayerLayoutSlot.topLeft,
        ),
        contains(PlayerActionId.back),
      );
      expect(find.byKey(const ValueKey("player-layout-item-topLeft-back")), findsOneWidget);

      await tapRemove(tester, removeKey);
      await tester.tap(
        find.byKey(const ValueKey("player-layout-remove-confirm")),
      );
      await tester.pumpAndSettle();
      expect(
        settings.playerLayoutSlot(
          PlayerHost.fullscreen,
          PlayerLayoutSlot.topLeft,
        ),
        [PlayerActionId.title],
      );
      expect(find.byKey(const ValueKey("player-layout-item-topLeft-back")), findsNothing);
    });

    testWidgets('小窗「更多」：警告会说明未放上画面的项将失去入口', (tester) async {
      await pumpEditor(tester, PlayerHost.smallWindow);

      await tapRemove(tester, "player-layout-remove-barRight-more");
      expect(find.text("移除「更多」？"), findsOneWidget);
      expect(find.textContaining("无法从「更多」打开"), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey("player-layout-remove-confirm")),
      );
      await tester.pumpAndSettle();

      expect(
        settings.playerLayoutSlot(
          PlayerHost.smallWindow,
          PlayerLayoutSlot.barRight,
        ),
        isNot(contains(PlayerActionId.more)),
      );
      expect(find.byKey(const ValueKey("player-layout-item-barRight-more")), findsNothing);
      // 移除后它回到托盘，随时可以再拖回来。
      expect(paletteKey(PlayerActionId.more), findsOneWidget);
    });

    testWidgets('多开「关闭这一路」：先确认再移除', (tester) async {
      await pumpEditor(tester, PlayerHost.tile);

      await tapRemove(tester, "player-layout-remove-barRight-closeTile");
      expect(find.text("移除「关闭这一路」？"), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey("player-layout-remove-confirm")),
      );
      await tester.pumpAndSettle();

      expect(
        settings.playerLayoutSlot(
          PlayerHost.tile,
          PlayerLayoutSlot.barRight,
        ),
        isNot(contains(PlayerActionId.closeTile)),
      );
      expect(
        find.byKey(const ValueKey("player-layout-item-barRight-closeTile")),
        findsNothing,
      );
    });

    testWidgets('普通项也可以是最后一项：移除前警告会清空整个场景', (tester) async {
      settings.setPlayerLayout(PlayerHost.windowed, {
        for (final slot in playerLayoutSlotsFor(PlayerHost.windowed))
          slot: slot == PlayerLayoutSlot.barLeft ? [PlayerActionId.refresh] : <PlayerActionId>[],
      });
      await pumpEditor(tester, PlayerHost.windowed);

      await tapRemove(tester, "player-layout-remove-barLeft-refresh");
      expect(find.text("清空当前场景？"), findsOneWidget);
      expect(find.textContaining("悬浮层会完全隐藏"), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey("player-layout-remove-confirm")),
      );
      await tester.pumpAndSettle();

      for (final slot in playerLayoutSlotsFor(PlayerHost.windowed)) {
        expect(
          settings.playerLayoutSlot(PlayerHost.windowed, slot),
          isEmpty,
          reason: '$slot',
        );
      }
    });
  });
}
