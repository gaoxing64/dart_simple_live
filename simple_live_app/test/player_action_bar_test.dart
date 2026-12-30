import 'package:simple_live_app/modules/live_room/player/live_player_osd.dart';
// 多开网格格子胶囊在最小合法格宽（kMultiPlayMinTileWidth = 240）下的无溢出回归测试。
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:simple_live_app/app/app_scroll_behavior.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/player/live_time_shift.dart';
import 'package:simple_live_app/modules/live_room/player/live_time_shift_bar.dart';
import 'package:simple_live_app/modules/live_room/player/player_osd_frame.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_bar.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_views.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';
import 'package:simple_live_app/modules/live_room/player/player_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_controls.dart';
import 'package:simple_live_app/modules/live_room/player/player_volume_action.dart';
import 'package:simple_live_app/services/local_storage_service.dart';

/// 跳过本地存储（Hive 在 widget test 的 fake-async 环境下不可用）。
/// windowed 宿主的音量颗绑的是总音量（`VolumeTarget.master`），构建时要读
/// `AppSettingsController.instance.playerVolume/playerMaxVolume`；
/// 画面尺寸的写入也会落一次盘，所以内存实现是必须的。
class _FakeSettings extends AppSettingsController {
  @override
  // ignore: must_call_super
  Future<void> onInit() async {}
}

class _FakeLocalStorage extends LocalStorageService {
  final _mem = <dynamic, dynamic>{};

  @override
  Future init() async {}

  @override
  T getValue<T>(dynamic key, T defaultValue) => _mem.containsKey(key) ? _mem[key] as T : defaultValue;

  @override
  Future setValue<T>(dynamic key, T value) async {
    _mem[key] = value;
  }

  @override
  Future removeValue<T>(dynamic key) async {
    _mem.remove(key);
  }
}

/// 与 `player_volume_action_test.dart` 同一套替身：音量与状态读写走真实现，只把
/// 「下发给 mpv」空掉——widget test 里没有原生播放器，碰 `player` 会去加载动态库。
class _FakeTile extends LiveRoomController {
  _FakeTile()
      : super(
          pSite: Sites.allSites.values.first,
          pRoomId: "r1",
          isSecondaryTile: true,
          tileSlot: 1,
        );

  @override
  Future<void> applyTargetVolume() async {}
}

/// 画面尺寸的写入会走到 `updateScaleMode` → 真播放器（media_kit 未初始化会抛）。
/// 这一路只验「档位与读数」，把下发那一步空掉。
class _FakeScaleTile extends _FakeTile {
  @override
  void updateScaleMode() {}
}

Widget _testFrame(LiveRoomController tile, {bool labelsOnly = false}) => PlayerOsdFrame(
      host: PlayerHost.windowed,
      layout: labelsOnly
          ? {
              PlayerLayoutSlot.barRight: [PlayerActionId.quality],
            }
          : null,
      itemBuilder: (a, s, m, l) => s == PlayerLayoutSlot.topLeft || s == PlayerLayoutSlot.topRight
          ? const SizedBox.shrink()
          : buildPlayerActionItem(
              action: a,
              host: PlayerHost.windowed,
              target: tile,
              page: tile,
              textStyle: null,
              compact: m.compact,
              iconSize: m.icon,
            ),
    );

void main() {
  setUp(() {
    Get.testMode = true;
    Get.put<LocalStorageService>(_FakeLocalStorage());
    Get.put<AppSettingsController>(_FakeSettings());
  });

  tearDown(() {
    Get.reset();
  });

  test('系统接管的移动端 PiP 不构建自绘播放控件', () {
    final controls = playerVideoControls(
      VideoState(),
      _FakeTile(),
      systemManagedControls: true,
    );
    expect(controls, isA<SizedBox>());
    expect(controls.key, const ValueKey('player-system-managed-pip-controls'));
  });

  testWidgets('从更多直接编辑，完成时返回原播放器', (t) async {
    final tile = _FakeTile();
    final settings = AppSettingsController.instance;
    settings.setPlayerLayout(PlayerHost.windowed, {
      PlayerLayoutSlot.topRight: [PlayerActionId.more],
    });
    await t.pumpWidget(
      GetMaterialApp(
        navigatorObservers: [FlutterSmartDialog.observer],
        builder: FlutterSmartDialog.init(),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 360,
              height: 202.5,
              child: LivePlayerOsd(
                page: tile,
                target: tile,
                visible: true,
                host: PlayerHost.windowed,
                onInteract: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('更多'));
    await t.pumpAndSettle();
    await t.tap(find.text('自定义 OSC'));
    await t.pumpAndSettle();
    expect(tile.editingLayout.value, isTrue);
    expect(
      t.getRect(find.byKey(const ValueKey('player-layout-surface-windowed'))),
      t.getRect(find.byType(LivePlayerOsd)),
    );
    await t.tapAt(const Offset(700, 500));
    await t.pumpAndSettle();
    expect(tile.editingLayout.value, isTrue);
    expect(
      find.byKey(const ValueKey('player-layout-surface-windowed')),
      findsOneWidget,
    );
    await t.tap(find.text('完成'));
    await t.pumpAndSettle();
    expect(tile.editingLayout.value, isFalse);
    expect(find.byTooltip('更多'), findsOneWidget);
  });

  testWidgets('没有收纳动作时，保留的更多按钮仍进入自定义 OSC', (t) async {
    var customized = false;
    await t.pumpWidget(
      GetMaterialApp(
        navigatorObservers: [FlutterSmartDialog.observer],
        builder: FlutterSmartDialog.init(),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: PlayerOverflowButton(
            host: PlayerHost.windowed,
            target: _FakeTile(),
            page: _FakeTile(),
            overflow: const [],
            menuItems: const [],
            buttonStyle: playerActionIconStyle(),
            onCustomize: () => customized = true,
          ),
        ),
      ),
    );
    await t.tap(find.byTooltip('更多'));
    await t.pumpAndSettle();
    expect(find.text('自定义 OSC'), findsOneWidget);
    await t.tap(find.text('自定义 OSC'));
    await t.pumpAndSettle();
    expect(customized, isTrue);
  });
  testWidgets('触屏窄窗四区及长标签按实测宽度收纳，禁用更多时可滚动', (t) async {
    for (final host in PlayerHost.values) {
      for (final more in [true, false]) {
        final config = {
          PlayerLayoutSlot.topLeft: [PlayerActionId.back],
          PlayerLayoutSlot.topRight: [
            PlayerActionId.screenshot,
            if (more) PlayerActionId.more,
          ],
          PlayerLayoutSlot.barLeft: [
            PlayerActionId.playPause,
            PlayerActionId.refresh,
            PlayerActionId.danmakuSettings,
          ],
          PlayerLayoutSlot.barRight: [
            PlayerActionId.quality,
            PlayerActionId.volume,
            PlayerActionId.fullscreenToggle,
          ],
        };
        await t.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
              child: Center(
                child: SizedBox(
                  width: 240,
                  height: 135,
                  child: PlayerOsdFrame(
                    host: host,
                    layout: config,
                    touchInput: true,
                    itemBuilder: (a, s, m, l) => SizedBox(key: ValueKey(a.id)),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(t.takeException(), isNull);
        expect(find.byKey(const ValueKey(PlayerActionId.back)), findsOneWidget);
        expect(
          find.byKey(const ValueKey(PlayerActionId.more)),
          more ? findsOneWidget : findsNothing,
        );
        expect(
          find.byType(SingleChildScrollView),
          more ? findsNothing : findsWidgets,
        );
        expect(
          t.getSize(find.byKey(const ValueKey(PlayerActionId.volume))).width,
          40,
        );
      }
    }
  });

  testWidgets('多开最小尺寸下返回、更多和底部按钮均在画面内', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 240,
            height: 135,
            child: PlayerOsdFrame(
              host: PlayerHost.tile,
              layout: null,
              tileLabel: '第 1 路',
              itemBuilder: (a, s, m, l) => SizedBox(key: ValueKey(a.id)),
            ),
          ),
        ),
      ),
    );
    for (final id in [
      PlayerActionId.back,
      PlayerActionId.more,
      PlayerActionId.volume,
      PlayerActionId.pick,
    ]) {
      expect(find.byKey(ValueKey(id)), findsOneWidget);
      expect(
        tester.getRect(find.byType(PlayerOsdFrame)).contains(tester.getCenter(find.byKey(ValueKey(id)))),
        isTrue,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('系统播放 HUD 存在时移除重复播放键并避开上下控制带', (tester) async {
    PlayerActionLayout? resolved;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 800,
            height: 400,
            child: PlayerOsdFrame(
              host: PlayerHost.fullscreen,
              layout: null,
              systemHud: true,
              itemBuilder: (action, slot, metrics, layout) {
                resolved = layout;
                return SizedBox(key: ValueKey(action.id));
              },
            ),
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey(PlayerActionId.playPause)), findsNothing);
    expect(
      resolved!.all.map((action) => action.id),
      isNot(contains(PlayerActionId.playPause)),
    );
    expect(
      resolved!.overflow.map((action) => action.id),
      isNot(contains(PlayerActionId.playPause)),
    );

    final frame = tester.getRect(find.byType(PlayerOsdFrame));
    expect(
      tester.getCenter(find.byKey(const ValueKey(PlayerActionId.back))).dy,
      greaterThanOrEqualTo(frame.top + frame.height * .09 - .5),
    );
    expect(
      tester.getCenter(find.byKey(const ValueKey(PlayerActionId.volume))).dy,
      lessThanOrEqualTo(frame.bottom - frame.height * .12 + .5),
    );
    expect(tester.takeException(), isNull);
  });
  // 页级 AppBar 那颗「更多」已并入窗口化 OSD 的 `⋮`，菜单必须列**全集**而不是
  // 条带放不下的那份子集：只列 overflow 时，已经在条带上摆着的「刷新」等在菜单里
  // 会消失，用户从页面顶栏点开的习惯就断了。同时这条用例钉住可见性判据也换成了
  // menuItems——overflow 只剩音量这种锚定件时，旧的 `actionableMenuItems(overflow)`
  // 会算出空、整颗 ⋮ 消失。
  testWidgets('窗口化 OSD 的 ⋮ 按 menuItems 判可见性，菜单列全集', (tester) async {
    final tile = _FakeTile();
    final layout = resolvePlayerActions(
      host: PlayerHost.windowed,
      availableWidth: 1200,
    );
    await tester.pumpWidget(
      GetMaterialApp(
        navigatorObservers: [FlutterSmartDialog.observer],
        builder: FlutterSmartDialog.init(),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: Center(
            child: PlayerOverflowButton(
              host: PlayerHost.windowed,
              target: tile,
              page: tile,
              // 只有锚定件：旧判据会把它滤空、整颗按钮不画。
              overflow: const [
                PlayerAction(id: PlayerActionId.volume, title: "音量"),
              ],
              menuItems: layout.all,
              buttonStyle: playerActionIconStyle(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.byTooltip("更多"),
      findsOneWidget,
      reason: 'menuItems 里可点的动作不为空，⋮ 就必须在',
    );

    await tester.tap(find.byTooltip("更多"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // 条带上本来就有的一颗：
    expect(find.text("刷新"), findsOneWidget);
    // 顶簇里的那颗（底栏根本不画它），只在菜单里出现：
    expect(find.text("截图"), findsOneWidget);
    expect(find.text("弹幕设置"), findsOneWidget);

    Utils.hideRightDialog();
    await tester.pump(const Duration(milliseconds: 400));
  });

  // 校验宽窗口化条带的左右贴边对齐，确保文字按钮不会挤占中间余量。
  testWidgets('宽窗口化条带：左簇贴左、右簇贴右，文字按钮不吃掉中间余量', (tester) async {
    final tile = _FakeTile();
    tile.currentQualityInfo.value = "原画";
    tile.currentLineInfo.value = "线路1";
    // 在播时最左颗是「暂停」；显式置位而不是靠默认 false，断言才真的检到翻面文案。
    tile.playingState.value = true;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: SizedBox(width: 900, child: _testFrame(tile))),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    final barRect = tester.getRect(find.byType(PlayerOsdFrame)).deflate(12);
    // 右簇最后一颗＝全屏颗（windowed 宿主的 `⋮` 归顶簇，底栏不画）。
    // 键帽（WidgetSpan）在 toPlainText 里是一个 U+FFFC，会让 byTooltip 的精确
    // 相等匹配落空，所以这里用正则匹配 label 子串。
    expect(
      tester.getRect(find.byTooltip(RegExp('全屏播放'))).right,
      moreOrLessEquals(barRect.right, epsilon: 0.5),
      reason: '右簇必须贴到条带右端，余量留在左右簇之间',
    );
    // 左簇第一颗是播放/暂停（在刷新左边），刷新紧随其后。
    expect(
      tester.getRect(find.byTooltip(RegExp('暂停'))).left,
      moreOrLessEquals(barRect.left, epsilon: 0.5),
      reason: '左簇贴左端',
    );
    // 左右簇之间那道空是真的空：音量颗（右簇第一颗）离左簇末端远大于按钮间距。
    expect(
      tester.getRect(find.byType(VolumeActionWidget)).left - tester.getRect(find.byTooltip("弹幕设置")).right,
      greaterThan(300),
    );
  });

  // 合并入口只展示当前主读数与下拉指示；完整摘要留给 tooltip。
  testWidgets('窄窗口化条带的合并入口保留清晰度主读数并显示下拉指示，不溢出', (tester) async {
    final tile = _FakeTile();
    tile.currentQualityInfo.value = "原画(1080P)";
    tile.currentLineInfo.value = "线路1备份备用";

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 360,
              child: _testFrame(tile, labelsOnly: true),
            ),
          ),
        ),
      ),
    );
    // RenderFlex 溢出在绘制阶段上报，多泵一帧保证异常已进采集器。
    await tester.pump();

    expect(
      tester.takeException(),
      isNull,
      reason: '合并入口在窄窗口化条带里必须可收缩，不许 RenderFlex 溢出',
    );
    expect(find.byType(TextButton), findsOneWidget);
    expect(find.text("原画(1080P)"), findsOneWidget);
    expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsOneWidget);
    expect(find.text("原画(1080P) · 线路1备份备用"), findsNothing);
    expect(tester.getSize(find.text("原画(1080P)")).width, lessThan(80));
  });

  testWidgets('合并后的清晰度与线路文字按钮带 Q 键帽 tooltip', (tester) async {
    final tile = _FakeTile();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Center(child: _testFrame(tile, labelsOnly: true))),
      ),
    );
    await tester.pump();

    final tooltips = tester.widgetList<Tooltip>(find.byType(Tooltip)).toList();
    expect(tooltips, hasLength(1), reason: '合并后的文字按钮只有一枚 tooltip');
    // 清晰度有默认键 Q：走 richMessage（label + 键帽）；线路没有快捷键：纯 message。
    final quality = tooltips.singleWhere(
      (t) => t.richMessage?.toPlainText().contains("清晰度与线路") ?? false,
    );
    expect(quality.richMessage, isNotNull);
    expect(quality.preferBelow, isFalse, reason: '底栏 tooltip 应优先向画面上方展开');
    expect(
      (quality.decoration as BoxDecoration).color,
      const Color(0xF2181A20),
      reason: '画面层 tooltip 固定使用深色悬浮底，不随浅色主题变成白底',
    );
  });

  testWidgets('fullscreen 臂产出的 Tooltip 带当前绑定键帽 F', (tester) async {
    final tile = _FakeTile();
    final w = buildPlayerActionItem(
      action: PlayerAction(id: PlayerActionId.fullscreenToggle, title: '全屏播放'),
      host: PlayerHost.windowed,
      target: tile,
      page: tile,
      textStyle: null,
    );
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: w)));
    final tooltip = tester.widget<Tooltip>(find.byType(Tooltip));
    expect(tooltip.richMessage, isNotNull, reason: '有默认绑定的动作应走 richMessage');
    expect(tooltip.richMessage!.toPlainText(), contains('全屏播放'));
    // 键帽那颗是 WidgetSpan：toPlainText() 只给出 U+FFFC（占位符），读不到它孩子的
    // 文字，所以「键帽是 F」不能按 toPlainText 断言（同 player_tooltip_test 的
    // _keycapText：把 WidgetSpan 的 child 单独 pump 一次，既拿到文字也证明它真能渲染）。
    final keycap = (tooltip.richMessage! as TextSpan).children!.whereType<WidgetSpan>().single.child;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: keycap)));
    expect(
      find.text('F'),
      findsOneWidget,
      reason: '键帽必须显示当前生效绑定的键（默认 fullscreen=F）',
    );
  });

  testWidgets('danmakuSettings 臂（无快捷键）仍是纯 message', (tester) async {
    final tile = _FakeTile();
    final w = buildPlayerActionItem(
      action: PlayerAction(id: PlayerActionId.danmakuSettings, title: '弹幕设置'),
      host: PlayerHost.windowed,
      target: tile,
      page: tile,
      textStyle: null,
    );
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: w)));
    final tooltip = tester.widget<Tooltip>(find.byType(Tooltip));
    expect(tooltip.richMessage, isNull);
    expect(tooltip.message, '弹幕设置');
  });

  testWidgets('画面尺寸：单击循环下一档（跨过自定义回到适应），并给出居中读数', (tester) async {
    final tile = _FakeScaleTile();
    final settings = AppSettingsController.instance;
    settings.scaleMode.value = 0;
    final w = buildPlayerActionItem(
      action: const PlayerAction(id: PlayerActionId.scale, title: '画面尺寸'),
      host: PlayerHost.windowed,
      target: tile,
      page: tile,
      textStyle: null,
    );
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: w)));
    await tester.pump();

    // 单击一次只换一档，且不该打开任何面板。
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    expect(tile.effectiveScaleMode, 1, reason: '单击应当直接到下一档');
    expect(tile.gestureTipText.value, "画面尺寸：拉伸");
    expect(find.text("适应"), findsNothing, reason: '单击不是展开列表');

    // 最后一档（自定义）之后回到第一档。
    settings.scaleMode.value = 5;
    await tester.pump();
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    expect(tile.effectiveScaleMode, 0, reason: '循环必须回绕，不能停在最后一档');

    // 居中提示的计时器收尾。
    await tester.pump(kPlayerTipDuration);
  });

  testWidgets('画面尺寸：长按展开完整列表，且不会顺带循环一档', (tester) async {
    final tile = _FakeScaleTile();
    final settings = AppSettingsController.instance;
    settings.scaleMode.value = 2;
    final w = buildPlayerActionItem(
      action: const PlayerAction(id: PlayerActionId.scale, title: '画面尺寸'),
      host: PlayerHost.windowed,
      target: tile,
      page: tile,
      textStyle: null,
    );
    // 长按会走 invokePlayerAction → showScaleModeInfo（横屏 800×600 下为右侧面板）。
    await tester.pumpWidget(
      GetMaterialApp(
        navigatorObservers: [FlutterSmartDialog.observer],
        builder: FlutterSmartDialog.init(),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(body: Center(child: w)),
      ),
    );
    await tester.pump();

    await tester.longPress(find.byType(IconButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text("适应"), findsOneWidget, reason: '长按要展开完整列表');
    expect(tile.effectiveScaleMode, 2, reason: '长按只开列表，不能把档位也顺带切了');

    Utils.hideRightDialog();
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('画面尺寸：桌面右键等效长按，展开列表且不切档', (tester) async {
    final tile = _FakeScaleTile();
    final settings = AppSettingsController.instance;
    settings.scaleMode.value = 2;
    final w = buildPlayerActionItem(
      action: const PlayerAction(id: PlayerActionId.scale, title: '画面尺寸'),
      host: PlayerHost.windowed,
      target: tile,
      page: tile,
      textStyle: null,
    );
    await tester.pumpWidget(
      GetMaterialApp(
        navigatorObservers: [FlutterSmartDialog.observer],
        builder: FlutterSmartDialog.init(),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(body: Center(child: w)),
      ),
    );
    await tester.pump();

    await tester.tap(find.byType(IconButton), buttons: kSecondaryButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text("适应"), findsOneWidget, reason: '桌面右键要展开完整列表');
    expect(tile.effectiveScaleMode, 2, reason: '右键只开列表，不能把档位也顺带切了');

    Utils.hideRightDialog();
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('横屏移动端更多面板：紧凑顶部 + 48dp 关闭热区 + 双列同屏 6 项且单滚动条', (tester) async {
    tester.view.physicalSize = const Size(851, 393);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    PlayerActionId? selected;
    const actions = [
      PlayerAction(id: PlayerActionId.debugInfo, title: '播放信息'),
      PlayerAction(id: PlayerActionId.autoExit, title: '定时关闭'),
      PlayerAction(id: PlayerActionId.share, title: '分享直播间'),
      PlayerAction(id: PlayerActionId.copyUrl, title: '复制链接'),
      PlayerAction(id: PlayerActionId.openApp, title: 'APP 中打开'),
    ];

    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppStyle.light(),
        scrollBehavior: const AppScrollBehavior(),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showActionMenu(
                title: '更多',
                items: actions,
                rightPanel: false,
                onCustomize: () {},
                onSelect: (id) => selected = id,
              ),
              child: const Text('打开更多'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开更多'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final sheetRect = tester.getRect(find.byType(BottomSheet));
    final dividerRect = tester.getRect(find.byType(Divider));
    final headerHeight = dividerRect.bottom - sheetRect.top;

    // 真实主题启用了 showDragHandle: true，这里同时钉住 showDragHandle: false 生效。
    expect(headerHeight, lessThanOrEqualTo(52));
    // 唯一关闭入口保持 M3 最小 48dp 可点热区（byTooltip 命中的是内部 40dp 视觉圆的 Tooltip，须量 IconButton 本身）。
    final closeSize = tester.getSize(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(IconButton),
      ),
    );
    expect(closeSize.width, greaterThanOrEqualTo(48));
    expect(closeSize.height, greaterThanOrEqualTo(48));
    // 全局 AppScrollBehavior 已包一层 Scrollbar，抽屉内不得重复挂载第二个。
    expect(find.byType(Scrollbar), findsOneWidget);
    // 6 项双列只需 3 行，整块面板高度小于旧的 9/16 上限（221dp）。
    expect(sheetRect.height, lessThanOrEqualTo(221));

    // 双列同屏显示全部 6 项，无需滚动。
    final customizeRect = tester.getRect(find.text('自定义 OSC'));
    final debugRect = tester.getRect(find.text('播放信息'));
    expect(
      customizeRect.center.dy,
      moreOrLessEquals(debugRect.center.dy, epsilon: 2),
    );
    expect(debugRect.left, greaterThan(customizeRect.right));
    for (final label in [
      '自定义 OSC',
      '播放信息',
      '定时关闭',
      '分享直播间',
      '复制链接',
      'APP 中打开',
    ]) {
      expect(
        sheetRect.contains(tester.getCenter(find.text(label))),
        isTrue,
        reason: '$label 必须在首屏可见',
      );
    }

    await tester.tap(find.text('分享直播间'));
    await tester.pumpAndSettle();
    expect(selected, PlayerActionId.share);
  });

  testWidgets('横屏移动端更多面板：奇数项 + 1.3x 大字号下不溢出且末项留左列', (tester) async {
    tester.view.physicalSize = const Size(851, 393);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });

    const actions = [
      PlayerAction(id: PlayerActionId.debugInfo, title: '播放信息'),
      PlayerAction(id: PlayerActionId.autoExit, title: '定时关闭'),
      PlayerAction(id: PlayerActionId.share, title: '分享直播间'),
      PlayerAction(id: PlayerActionId.copyUrl, title: '复制链接'),
    ];

    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppStyle.light(),
        scrollBehavior: const AppScrollBehavior(),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: Builder(
            builder: (_) => TextButton(
              onPressed: () => showActionMenu(
                title: '更多操作与设置长标题验证',
                items: actions,
                rightPanel: false,
                onCustomize: () {},
                onSelect: (_) {},
              ),
              child: const Text('打开更多'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开更多'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(find.byType(BottomSheet), findsOneWidget);
    for (final label in ['自定义 OSC', '播放信息', '定时关闭', '分享直播间', '复制链接']) {
      expect(find.text(label), findsOneWidget);
    }
    final sheetRect = tester.getRect(find.byType(BottomSheet));
    expect(
      tester.getRect(find.text('复制链接')).right,
      lessThan(sheetRect.center.dx),
      reason: '奇数项末行只剩左列',
    );

    Get.back();
    await tester.pumpAndSettle();
  });

  testWidgets('横屏窄宽或超大字号或单项时回退单列', (tester) async {
    Future<void> pumpCase({
      required Size size,
      required double textScale,
      required List<PlayerAction> items,
      required VoidCallback? onCustomize,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;

      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppStyle.light(),
          scrollBehavior: const AppScrollBehavior(),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(
            body: TextButton(
              onPressed: () => showActionMenu(
                title: '更多',
                items: items,
                rightPanel: false,
                onCustomize: onCustomize,
                onSelect: (_) {},
              ),
              child: const Text('打开更多'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开更多'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });

    const twoItems = [
      PlayerAction(id: PlayerActionId.debugInfo, title: '播放信息'),
      PlayerAction(id: PlayerActionId.autoExit, title: '定时关闭'),
    ];

    // 宽度 400 < 420 阈值 → 单列。
    await pumpCase(
      size: const Size(400, 393),
      textScale: 1.0,
      items: twoItems,
      onCustomize: null,
    );
    expect(
      tester.getRect(find.text('定时关闭')).top,
      greaterThan(tester.getRect(find.text('播放信息')).bottom),
    );
    Get.back();
    await tester.pumpAndSettle();

    // 1.6x 以上字号（14 * 1.7 = 23.8 > 22）→ 单列。
    await pumpCase(
      size: const Size(851, 393),
      textScale: 1.7,
      items: twoItems,
      onCustomize: null,
    );
    expect(
      tester.getRect(find.text('定时关闭')).top,
      greaterThan(tester.getRect(find.text('播放信息')).bottom),
    );
    Get.back();
    await tester.pumpAndSettle();

    // 单项 → 单列。
    await pumpCase(
      size: const Size(851, 393),
      textScale: 1.0,
      items: const [PlayerAction(id: PlayerActionId.debugInfo, title: '播放信息')],
      onCustomize: null,
    );
    expect(find.byType(ListView), findsOneWidget);
    Get.back();
    await tester.pumpAndSettle();
  });

  testWidgets('竖屏短菜单紧贴内容高度且长列表保持 9/16 上限', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppStyle.light(),
        scrollBehavior: const AppScrollBehavior(),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: Column(
            children: [
              TextButton(
                onPressed: () => showActionMenu(
                  title: '更多',
                  items: const [
                    PlayerAction(id: PlayerActionId.debugInfo, title: '播放信息'),
                  ],
                  rightPanel: false,
                  onCustomize: () {},
                  onSelect: (_) {},
                ),
                child: const Text('打开短菜单'),
              ),
              TextButton(
                onPressed: () => Utils.showBottomSheet(
                  title: '播放信息',
                  child: ListView.builder(
                    itemCount: 12,
                    itemBuilder: (_, i) => ListTile(title: Text('项目 $i')),
                  ),
                ),
                child: const Text('打开长列表'),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开短菜单'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final sheetRect = tester.getRect(find.byType(BottomSheet));
    final customizeRect = tester.getRect(find.text('自定义 OSC'));
    final debugRect = tester.getRect(find.text('播放信息'));
    expect(debugRect.top, greaterThan(customizeRect.bottom), reason: '竖屏应保持单列');
    expect(sheetRect.height, lessThan(260), reason: '仅 2 项时不应拉满屏幕高度');

    Get.back();
    await tester.pumpAndSettle();

    await tester.tap(find.text('打开长列表'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.byType(BottomSheet)).height,
      lessThanOrEqualTo(844 * 9 / 16 + 0.5),
      reason: '竖屏非 shrinkWrap 列表应维持 9/16 上限，避免被拉高到 78%',
    );

    Get.back();
    await tester.pumpAndSettle();
  });

  testWidgets('横屏底部抽屉突破 9/16 高度上限并避让键盘', (tester) async {
    tester.view.physicalSize = const Size(851, 393);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.view.resetViewInsets();
    });

    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppStyle.light(),
        scrollBehavior: const AppScrollBehavior(),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: TextButton(
            onPressed: () => Utils.showBottomSheet(
              title: '播放信息',
              child: ListView.builder(
                itemCount: 12,
                itemBuilder: (_, i) => ListTile(title: Text('项目 $i')),
              ),
            ),
            child: const Text('打开列表'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开列表'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final sheetRect = tester.getRect(find.byType(BottomSheet));
    // 旧上限为 393 * 9 / 16 = 221dp；新上限为 393 * 0.88 ≈ 346dp。
    expect(sheetRect.height, greaterThan(320));
    expect(find.text('项目 5').hitTestable(), findsOneWidget);

    tester.view.viewInsets = const FakeViewPadding(bottom: 140);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.byType(ListView)).bottom,
      lessThanOrEqualTo(393 - 140),
      reason: '内容区必须位于键盘上方',
    );

    tester.view.viewInsets = const FakeViewPadding(bottom: 220);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.byType(ListView)).bottom,
      lessThanOrEqualTo(393 - 220),
      reason: '大键盘抬起时内容区仍应位于键盘上方且不溢出',
    );

    Get.back();
    await tester.pumpAndSettle();
  });

  testWidgets('紧凑与矮视口收紧顶底栏和时移栏高度，宽屏与横屏全屏保持 48dp', (tester) async {
    LiveTimeShiftController makeTimeShift() => LiveTimeShiftController(
          read: () => (position: 100.0, ranges: [(start: 40.0, end: 100.0)]),
          seek: (_) async {},
          reopen: () async {},
          play: () async {},
          tip: (_) {},
          onDrag: (_) {},
          clearDanmaku: () {},
        );

    final compactCases = [
      (size: const Size(360, 202.5), touch: true, host: PlayerHost.windowed),
      (size: const Size(360, 202.5), touch: false, host: PlayerHost.windowed),
      (size: const Size(390, 219), touch: true, host: PlayerHost.windowed),
      (size: const Size(420, 236), touch: false, host: PlayerHost.windowed),
      (size: const Size(480, 270), touch: false, host: PlayerHost.windowed),
    ];

    for (final testCase in compactCases) {
      final ts = makeTimeShift()
        ..start(60)
        ..sample();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox.fromSize(
                size: testCase.size,
                child: PlayerOsdFrame(
                  host: testCase.host,
                  layout: null,
                  touchInput: testCase.touch,
                  timeShift: ts,
                  itemBuilder: (a, s, m, l) => SizedBox(key: ValueKey(a.id)),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(
        tester.takeException(),
        isNull,
        reason: '${testCase.size} touch=${testCase.touch}',
      );
      final topHeight = tester.getSize(find.byKey(const ValueKey(PlayerActionId.back))).height;
      final bottomBtnHeight = tester.getSize(find.byKey(const ValueKey(PlayerActionId.volume))).height;
      final timeShiftBar = tester.widget<LiveTimeShiftBar>(
        find.byType(LiveTimeShiftBar),
      );
      final bottomTotalHeight = tester.getSize(find.byType(LiveTimeShiftBar)).height;
      expect(
        topHeight,
        36,
        reason: '${testCase.size} touch=${testCase.touch} 顶栏',
      );
      expect(
        bottomBtnHeight,
        36,
        reason: '${testCase.size} touch=${testCase.touch} 底栏',
      );
      expect(timeShiftBar.dense, isTrue, reason: '${testCase.size} 时移栏应进入紧凑档');
      expect(bottomTotalHeight, 64, reason: '${testCase.size} 时移栏(28)+底栏(36)');
      expect(topHeight + bottomTotalHeight, 100);
      expect(
        (topHeight + bottomTotalHeight) / testCase.size.height,
        lessThan(0.5),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      ts.dispose();
    }

    final regularCases = [
      (size: const Size(844, 390), touch: true, host: PlayerHost.fullscreen),
      (size: const Size(1280, 720), touch: false, host: PlayerHost.windowed),
    ];

    for (final testCase in regularCases) {
      final ts = makeTimeShift()
        ..start(60)
        ..sample();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox.fromSize(
                size: testCase.size,
                child: PlayerOsdFrame(
                  host: testCase.host,
                  layout: null,
                  touchInput: testCase.touch,
                  timeShift: ts,
                  itemBuilder: (a, s, m, l) => SizedBox(key: ValueKey(a.id)),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '${testCase.size}');
      final timeShiftBar = tester.widget<LiveTimeShiftBar>(
        find.byType(LiveTimeShiftBar),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey(PlayerActionId.back))).height,
        48,
      );
      expect(
        tester.getSize(find.byKey(const ValueKey(PlayerActionId.volume))).height,
        48,
      );
      expect(timeShiftBar.dense, isFalse);
      expect(tester.getSize(find.byType(LiveTimeShiftBar)).height, 96);
      await tester.pumpWidget(const SizedBox.shrink());
      ts.dispose();
    }
  });
}
