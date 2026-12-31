// 「多开中进全屏 → 关掉副格」后半态的回归。
//
// 根因：关掉最后一路副格时 `MultiPlaySession.refreshWindowFloor` 走 !isActive 分支，
// 把窗口 setSize 回「进多开前」的尺寸；而此刻 OS 窗口还在全屏——window_manager 的
// `setBounds` 就是一次 `SetWindowPos`（windows/window_manager.cpp:742），既不退全屏、
// 也不动 C++ 侧 `g_is_window_fullscreen`——于是窗口缩回窗口化尺寸，Dart 侧
// `fullScreenState` 仍是 true，停在「在全屏、画面却不全屏」的半态。
// 修复：全屏态（小窗 implies fullScreenState==true）下本方法一概不摆窗口几何，
// 也不采还原点；几何归 `exitFull` 消费的 `_lastWindowSize` 管。
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/multi_play/multi_play_session.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_views.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';
import 'package:simple_live_app/routes/live_room_route_args.dart';
import 'package:simple_live_app/services/window_service.dart';

/// 跳过本地存储（Hive 在 fake-async 环境下不可用）。
class _FakeSettings extends AppSettingsController {
  @override
  // ignore: must_call_super
  Future<void> onInit() async {}
}

/// 弹幕字号重算走布局驱动（读真实弹幕区高度），与本用例无关，空掉。
class _FakeWindowService extends WindowService {}

/// 音量下发会惰性构造真播放器（media_kit `Player` → `DynamicLibrary.open`），
/// 单测环境没有 libmpv，一律空转——本文件守护的是窗口几何，不是音量。
class _FakeRoom extends LiveRoomController {
  _FakeRoom()
      : super(
          pSite: Sites.allSites.values.first,
          pRoomId: "r1",
        );

  @override
  Future<void> applyTargetVolume() async {}
}

class _FakeTile extends LiveRoomController {
  int initMediaCount = 0;
  int syncMediaCount = 0;

  @override
  void initMediaControls() {
    initMediaCount++;
  }

  @override
  void syncMediaControls() {
    syncMediaCount++;
  }

  _FakeTile()
      : super(
          pSite: Sites.allSites.values.last,
          pRoomId: "r2",
          isSecondaryTile: true,
          tileSlot: 1,
        );

  @override
  Future<void> applyTargetVolume() async {}
}

/// 记录真实的 GetX 注册与销毁，不启动本地解码器和网络请求。
class _LifecycleTile extends _FakeTile {
  int initCount = 0;
  int released = 0;

  @override
  // ignore: must_call_super
  void onInit() {
    initCount++;
  }

  @override
  // ignore: must_call_super
  void onClose() {
    released++;
    disposeStream();
  }
}

class _ExitProbe extends _FakeRoom {
  int fullExits = 0;
  int smallExits = 0;

  @override
  void exitFull() {
    fullExits++;
  }

  @override
  Future<void> exitSmallWindow() async {
    smallExits++;
  }
}

/// 下限计算要读各格 `player.state`（真播放器），本文件不关心排布，覆写成定值——
/// 守护的是「几何摆不摆」，不是「下限算多少」。
class _FakeSession extends MultiPlaySession {
  _FakeSession(super.page);

  @override
  Size requiredMinimumWindowSize() => const Size(900, 700);
}

/// 一次窗口调用：方法名 + 关键参数。
typedef _Call = ({String method, Map<Object?, Object?> args});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<_Call> calls;

  /// 当前 `getBounds` 回报的窗口外框（全屏期换成显示器矩形）。
  late Rect bounds;

  setUp(() {
    Get.testMode = true;
    Get.put<AppSettingsController>(_FakeSettings());
    Get.put<WindowService>(_FakeWindowService());
    calls = <_Call>[];
    bounds = const Rect.fromLTWH(320, 180, 1000, 700);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('window_manager'), (call) async {
      calls.add((
        method: call.method,
        args: call.arguments is Map ? Map<Object?, Object?>.from(call.arguments as Map) : <Object?, Object?>{},
      ));
      switch (call.method) {
        case 'getBounds':
          return {
            'x': bounds.left,
            'y': bounds.top,
            'width': bounds.width,
            'height': bounds.height,
          };
        case 'isMaximized':
          return false;
        case 'isFullScreen':
          return false;
      }
      return null;
    });
  });

  tearDown(() {
    Get.reset();
  });

  /// 只保留**会改窗口摆放**的调用；读取类（getBounds/isMaximized）与
  /// setMinimumSize（只存值）都不算。
  List<_Call> placements() => calls.where((c) => c.method == 'setBounds' || c.method == 'setFullScreen').toList();

  test('路由持有独立会话，关闭首格和退出页面各自只释放一次', () async {
    final first = _LifecycleTile()
      ..isSecondaryTile = false
      ..tileSlot = 0;
    final owner = Get.put(LiveRoomSessionController(first));
    final session = owner.session;
    final second = _LifecycleTile()..attachHostSession(session);
    Get.put<LiveRoomController>(second, tag: second.getxTag);
    session.slots.add(second);
    session.enabled.value = true;
    first.windowMaxState.value = true;
    first.smallWindowState.value = true;
    expect(first.initCount, 1);
    session.removeTile(first);
    expect(first.released, 1);
    expect(second.initCount, 1);
    expect(second.released, 0);
    expect(second.initMediaCount, greaterThan(0));
    expect(second.syncMediaCount, greaterThan(0));
    expect(first.allowsWindowOps, isFalse);
    expect(second.windowMaxState.value, isTrue);
    expect(second.smallWindowState.value, isTrue);
    expect(first.smallWindowState.value, isFalse);
    expect(session.page, same(second));
    expect(Get.isRegistered<LiveRoomSessionController>(), isTrue);
    expect(Get.isRegistered<LiveRoomController>(tag: first.getxTag), isFalse);
    Get.delete<LiveRoomSessionController>();
    session.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(first.released, 1);
    expect(second.released, 1);
    expect(Get.isRegistered<LiveRoomController>(tag: second.getxTag), isFalse);
  });

  test('关闭首格沿用幸存播放器并转交全屏、焦点和页签，重复关闭安全', () async {
    final first = _FakeRoom();
    final session = _FakeSession(first);
    first.attachHostSession(session);
    first.fullScreenState.value = true;
    first.chatTab.value = 2;
    final second = _FakeTile()..attachHostSession(session);
    final third = _FakeTile()..attachHostSession(session);
    session.slots.addAll([second, third]);
    session.enabled.value = true;
    session.focusSlot(2);
    session.removeTile(first);
    session.removeTile(first);
    expect(session.page, same(second));
    expect(session.focused, same(third));
    expect(second.tileSlot, 0);
    expect(third.tileSlot, 1);
    expect(second.chatTab.value, 2);
    expect(second.fullScreenState.value, isTrue);
    expect(second.allowsWindowOps, isTrue);
    expect(first.allowsWindowOps, isFalse);
    session.removeTile(second);
    session.removeTile(third);
    expect(session.slots.single, same(third));
    expect(session.isActive, isFalse);
    expect(third.fullScreenState.value, isTrue);
    expect(third.volumeFactor.value, 1.0);
    second.disposeStream();
    third.disposeStream();
    await Future<void>.delayed(Duration.zero);
    expect(placements(), isEmpty);
  });

  test('复合返回按宿主退出全屏、退出小窗或只关闭发起的多开窗格', () async {
    final page = _ExitProbe();
    PlayerActionDispatcher.back(PlayerHost.fullscreen, page, page);
    expect(page.fullExits, 1);
    page.smallWindowState.value = true;
    PlayerActionDispatcher.back(PlayerHost.smallWindow, page, page);
    expect(page.smallExits, 1);

    final first = _FakeRoom();
    final session = _FakeSession(first);
    first.attachHostSession(session);
    final closing = _FakeTile()..attachHostSession(session);
    final remaining = _FakeTile()..attachHostSession(session);
    session.slots.addAll([closing, remaining]);
    session.enabled.value = true;
    PlayerActionDispatcher.back(PlayerHost.tile, first, closing);
    expect(session.slots, [first, remaining]);
    expect(session.focused, same(first));
    await Future<void>.delayed(Duration.zero);
    first.disposeStream();
    remaining.disposeStream();
  });

  test('会话销毁后拒绝异步加格，避免重新注册后无人回收', () {
    final first = _FakeRoom();
    final session = _FakeSession(first);
    session.dispose();
    expect(() => session.addRoom(Sites.allSites.values.last, 'late'), returnsNormally);
    expect(session.slots, [first]);
    expect(() => session.addRooms([LiveRoomTarget(site: Sites.allSites.values.last, roomId: 'late')]), returnsNormally);
    expect(session.slots, [first]);
  });

  test('异步会话在页面退出后才回来时，不再建格或注册播放器', () {
    final first = _FakeRoom();
    final session = _FakeSession(first);
    session.dispose();
    expect(
      () => session.addRooms([LiveRoomTarget(site: Sites.allSites.values.last, roomId: 'late')]),
      returnsNormally,
    );
    expect(session.slots, [first]);
  });

  test('窗口态下关掉最后一路副格：还原多开前尺寸（现有行为不变）', () async {
    final page = _FakeRoom();
    final session = _FakeSession(page);
    session.enabled.value = true;
    final tile = _FakeTile();
    tile.attachHostSession(session);
    session.slots.add(tile);

    // 进多开：采到还原点 1000×700，下限 900×700（当前尺寸已不低于下限）。
    await session.refreshWindowFloor();

    calls.clear();
    session.removeTile(tile);
    await Future<void>.delayed(Duration.zero);

    final restores = placements().where((c) => c.args['width'] != null).toList();
    expect(restores, hasLength(1));
    expect(restores.single.args['width'], 1000.0);
    expect(restores.single.args['height'], 700.0);
    expect(page.fullScreenState.value, isFalse);
  });

  test('全屏态下关掉最后一路副格：一笔摆窗都不落，状态停在全屏', () async {
    final page = _FakeRoom();
    final session = _FakeSession(page);
    session.enabled.value = true;
    final tile = _FakeTile();
    tile.attachHostSession(session);
    session.slots.add(tile);
    await session.refreshWindowFloor();

    // 进全屏：只翻旗标——守卫读的就是它；OS 侧几何由 window_manager 自己管。
    page.fullScreenState.value = true;

    calls.clear();
    session.removeTile(tile);
    await Future<void>.delayed(Duration.zero);

    expect(
      placements(),
      isEmpty,
      reason: '全屏期 setSize 会把 OS 全屏窗改小（SetWindowPos 不退全屏），'
          '而 fullScreenState 仍是 true → 「在全屏、画面却不全屏」。',
    );
    expect(page.fullScreenState.value, isTrue);
    // 下限照样交还常规值：setMinimumSize 只存值、不碰摆放。
    final minCalls = calls.where((c) => c.method == 'setMinimumSize').toList();
    expect(minCalls, hasLength(1));
    expect(minCalls.single.args['width'], 436.0);
    expect(minCalls.single.args['height'], 280.0);
  });

  test('全屏期加入的一路：不把显示器矩形采成还原点', () async {
    final page = _FakeRoom();
    final session = _FakeSession(page);
    session.enabled.value = true;
    final tile = _FakeTile();
    tile.attachHostSession(session);
    session.slots.add(tile);

    // 全屏期 getBounds 回报的是显示器矩形（真实全屏窗就是这个尺寸）。
    bounds = const Rect.fromLTWH(0, 0, 1920, 1080);
    page.fullScreenState.value = true;
    await session.refreshWindowFloor();

    // 退满屏：窗口几何由 exitFull 摆回，这里只翻旗标。
    page.fullScreenState.value = false;
    bounds = const Rect.fromLTWH(320, 180, 1000, 700);

    calls.clear();
    session.removeTile(tile);
    await Future<void>.delayed(Duration.zero);

    expect(
      placements().where((c) => c.args['width'] != null),
      isEmpty,
      reason: '全屏期采到的「还原点」是显示器矩形，拿它摆窗口会把窗口撑满屏幕；'
          '没采就不该有还原可摆。',
    );
  });
}
