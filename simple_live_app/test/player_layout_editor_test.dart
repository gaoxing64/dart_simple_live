// 可视化布局编辑器的交互回归：托盘拖入、跨区搬家、垃圾桶/× 移除、落点限制、
// 点击分区聚焦、关键项移除警告、通用布局与场景作用域。拖拽走窗口平台（测试 VM 是 Windows，编辑器用即时 Draggable）。
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:simple_live_app/modules/live_room/player/player_layout_editor_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';
import 'package:simple_live_app/modules/live_room/player/player_layout.dart';
import 'package:simple_live_app/modules/settings/player_layout_settings_page.dart';
import 'package:simple_live_app/services/local_storage_service.dart';

class _FakeStorage extends LocalStorageService {
  bool fail = false;
  final Map<dynamic, dynamic> values = {};

  @override
  T getValue<T>(dynamic key, T defaultValue) => values.containsKey(key) ? values[key] as T : defaultValue;

  @override
  Future setValue<T>(dynamic key, T value) async {
    if (fail) throw StateError('storage unavailable');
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

  Finder key(String name) => find.byKey(ValueKey('player-layout-$name'));
  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets('选择素材、移动和撤销只改变草稿，完成后落盘', (t) async {
    await pumpEditor(t, PlayerHost.windowed);
    await tap(t, paletteKey(PlayerActionId.copyUrl));
    expect(key('item-barLeft-copyUrl'), findsOneWidget);
    await tap(t, find.text('右下角'));
    expect(key('item-barRight-copyUrl'), findsOneWidget);
    expect(settings.hasCustomPlayerLayout, isFalse);
    await tap(t, key('undo'));
    expect(key('item-barLeft-copyUrl'), findsOneWidget);
    await tap(t, key('done'));
    settings.loadPlayerLayout();
    expect(settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barLeft), contains(PlayerActionId.copyUrl));
  });

  testWidgets('拖到控件之前会插入，拖到另一区域可移动', (t) async {
    await pumpEditor(t, PlayerHost.windowed);
    await dragTo(t, paletteKey(PlayerActionId.copyUrl), key('item-barLeft-refresh'));
    final item = key('item-barLeft-copyUrl');
    expect(item, findsOneWidget);
    expect(t.getCenter(item).dx, lessThan(t.getCenter(key('item-barLeft-refresh')).dx));
    await dragTo(t, item, focusBlock(PlayerLayoutSlot.barRight));
    expect(key('item-barRight-copyUrl'), findsOneWidget);
  });

  testWidgets('把按钮拖回自身不会追加到所在分区末尾', (t) async {
    await pumpEditor(t, PlayerHost.windowed);
    final first = key('item-barLeft-playPause');
    final before = first;
    final gesture = await t.startGesture(t.getCenter(first));
    await t.pump();
    await gesture.moveBy(const Offset(2, 2));
    await t.pump();
    await gesture.moveTo(t.getCenter(before));
    await t.pump();
    await gesture.up();
    await t.pumpAndSettle();
    final ids = settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barLeft);
    expect(ids.take(2), [PlayerActionId.playPause, PlayerActionId.refresh]);
  });

  testWidgets('空白分区聚焦、非法落点拦截、切换场景清除聚焦', (t) async {
    await pumpEditor(t, PlayerHost.windowed);
    await tap(t, focusBlock(PlayerLayoutSlot.topLeft));
    expect(t.widget<ActionChip>(paletteKey(PlayerActionId.copyUrl)).onPressed, isNull);
    await tap(t, paletteKey(PlayerActionId.title));
    expect(key('item-topLeft-title'), findsOneWidget);
    await tap(t, key('scene-tile'));
    expect(key('item-topLeft-title'), findsNothing);
    expect(key('focus-tile-topLeft'), findsOneWidget);
    await tap(t, key('scene-windowed'));
    expect(key('item-topLeft-title'), findsOneWidget);
    expect(t.widget<ActionChip>(paletteKey(PlayerActionId.copyUrl)).onPressed, isNotNull);
  });

  for (final host in PlayerHost.values) {
    testWidgets('$host 返回和更多可移除，允许撤销、取消并恢复', (t) async {
      await pumpEditor(t, host);
      for (final name in ['topLeft-back', 'topRight-more']) {
        await tap(t, key('item-$name'));
        await tap(t, key('remove-$name'));
        await tap(t, key('remove-cancel'));
        expect(key('item-$name'), findsOneWidget);
        await tap(t, key('remove-$name'));
        await tap(t, key('remove-confirm'));
        expect(key('item-$name'), findsNothing);
        await tap(t, key('undo'));
        expect(key('item-$name'), findsOneWidget);
      }
    });
  }

  testWidgets('存储异常时保留草稿，重试成功后才通知播放器', (t) async {
    await pumpEditor(t, PlayerHost.windowed);
    final storage = LocalStorageService.instance as _FakeStorage;
    storage.fail = true;
    await tap(t, paletteKey(PlayerActionId.copyUrl));
    await tap(t, key('done'));
    expect(settings.hasCustomPlayerLayout, isFalse);
    expect(find.textContaining('保存失败'), findsOneWidget);
    storage.fail = false;
    await tap(t, key('done'));
    expect(settings.hasCustomPlayerLayout, isTrue);
  });

  testWidgets('系统返回可取消放弃，确认后不写入', (t) async {
    await pumpEditor(t, PlayerHost.windowed);
    await tap(t, paletteKey(PlayerActionId.copyUrl));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(t, key('discard-cancel'));
    expect(key('item-barLeft-copyUrl'), findsOneWidget);
    await tap(t, find.byTooltip('取消'));
    await tap(t, key('discard-confirm'));
    expect(settings.hasCustomPlayerLayout, isFalse);
  });

  for (final size in [
    const Size(320, 568),
    const Size(360, 640),
    const Size(390, 844),
    const Size(800, 360),
    const Size(240, 135),
    const Size(1280, 720),
    const Size(1920, 1080)
  ]) {
    testWidgets('设置预览 $size 无裁切并保持比例，素材可滚动访问', (t) async {
      await pumpEditor(t, PlayerHost.windowed, size: size);
      final surface = t.getSize(key('surface-windowed'));
      expect(surface.aspectRatio, closeTo(16 / 9, .01));
      expect(t.takeException(), isNull);
      await t.ensureVisible(key('reset-all'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('实时画布与原画面重合，切换场景改用模拟预览，切回保持草稿', (t) async {
    const rect = Rect.fromLTWH(0, 54, 360, 202.5);
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(GetMaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: PlayerLayoutWorkbench(host: PlayerHost.windowed, liveBounds: () => rect))));
    await t.pumpAndSettle();
    expect(t.getRect(key('surface-windowed')), rect);
    await tap(t, key('scene-fullscreen'));
    expect(key('mock-fullscreen'), findsOneWidget);
    await tap(t, key('scene-windowed'));
    expect(t.getRect(key('surface-windowed')), rect);
    expect(t.takeException(), isNull);
  });

  test('撤销保留最近 50 步，跨场景重置、独立设置也可撤销', () {
    final session =
        PlayerLayoutEditorSession(const PlayerLayoutState(), PlayerHost.tile, touch: true, canSmallWindow: true);
    session.toggleScope();
    session.remove(PlayerActionId.back);
    session.host = PlayerHost.windowed;
    expect(session.layout[PlayerLayoutSlot.topLeft], contains(PlayerActionId.back));
    session.reset(all: true);
    session.undo();
    session.undo();
    expect(session.host, PlayerHost.tile);
    expect(session.scoped, isTrue);
    expect(session.layout[PlayerLayoutSlot.topLeft], contains(PlayerActionId.back));
    for (var i = 0; i < 60; i++) {
      session.toggleScope();
    }
    var count = 0;
    while (session.canUndo) {
      session.undo();
      count++;
    }
    expect(count, 50);
  });
}
