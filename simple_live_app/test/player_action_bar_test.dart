// 多开网格格子胶囊的最小宽度回归。
//
// Task 9 把格子胶囊接上共用 renderer 后，按钮簇多了弹幕开关（共五颗）：按桌面
// 36×36 的 chrome 摆，240 宽的格子（`kMultiPlayMinTileWidth`）里底部两条胶囊
// （信息胶囊最小 66 + 按钮胶囊 ~184）会顶过 chrome Row 的 224 可用宽，名字被挤成
// 0 再溢出（RenderFlex overflow）。溢出正是「大窗口看不见、把窗口缩小才炸」的那类
// bug，所以用例钉在**最小合法格宽**上，动作切片用 tile 宿主真实的那一份。
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/models/layout/multi_play_layout.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_bar.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';
import 'package:simple_live_app/modules/live_room/player/player_controller.dart';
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

/// 左信息胶囊的替身：只复刻它的**硬最小宽度**——按 `multi_play_tile.dart` 的
/// `_buildInfoPill` 结构（内边距 6/2 + 序号牌 22 + 间距 6 + ▾ 30，名字是 Flexible、
/// 会被挤到 0），最小合计 66。不能偷懒用 SizedBox(width: 66)：分配变窄时它的宽度会
/// 被直接夹小、不报溢出，这条用例就在溢出形态下「假过」。
Widget _buildInfoPillStandIn() {
  return const Padding(
    padding: EdgeInsets.only(left: 6, right: 2),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(width: 22, height: 22),
        SizedBox(width: 6),
        SizedBox(width: 30, height: 30),
      ],
    ),
  );
}

void main() {
  setUp(() {
    Get.testMode = true;
    Get.put<LocalStorageService>(_FakeLocalStorage());
    Get.put<AppSettingsController>(_FakeSettings());
  });

  tearDown(() {
    Get.reset();
  });

  testWidgets('格子最小宽度 224 可用：紧凑密度胶囊不溢出', (tester) async {
    final tile = _FakeTile();
    // 与格子调用点同一片：tile 宿主的 core 件平铺、其余进 ⋮；pick 由信息胶囊渲染，
    // 这里滤掉。canCloseTile 取 true——主格之外的格子才是宽度压力最大的一片。
    final layout = resolvePlayerActions(
      host: PlayerHost.tile,
      availableWidth: double.infinity,
      canCloseTile: true,
    );
    final bar = layout.bar.where((e) => e.id != PlayerActionId.pick).toList();
    expect(
      bar.map((e) => e.id).toList(),
      [
        PlayerActionId.danmakuToggle,
        PlayerActionId.volume,
        // 画面尺寸上 OSD 后顶掉了全屏那颗的位置（全屏仍有双击与 ⋮ 两个入口）。
        PlayerActionId.scale,
        PlayerActionId.closeTile,
      ],
      reason: '胶囊必须是 tile 宿主真实的 4 颗 + ⋮ = 5 颗 chrome，宽度断言才不空转',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            // 240（kMultiPlayMinTileWidth）− 16：格子底部 chrome 是
            // `Positioned(left: 8, right: 8, …)`，内缩取自 multi_play_tile.dart。
            child: SizedBox(
              width: kMultiPlayMinTileWidth - 16,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(child: _buildInfoPillStandIn()),
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(color: Colors.black54),
                    child: PlayerActionBar(
                      host: PlayerHost.tile,
                      target: tile,
                      // 条带只在 fullscreenToggle 一处读 page 的窗口级旗标
                      // （smallWindowState/fullScreenState），替身默认 false 足够排这一版。
                      page: tile,
                      bar: bar,
                      overflow: layout.overflow,
                      hug: true,
                      compact: true,
                      onCloseTile: () {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    // RenderFlex 溢出在绘制阶段上报，多泵一帧保证异常已经进采集器。
    await tester.pump();

    expect(
      tester.takeException(),
      isNull,
      reason: '最小合法格宽下两颗胶囊都不许溢出',
    );

    // 上面的「没溢出」不能因为压根没排出来而空过：五颗按钮真的渲染了，且胶囊
    // 宽度就是紧凑密度的 5×30=150（把紧凑尺寸临时抬回 36，这里与上面的溢出
    // 断言应当一起变红）。
    expect(find.byType(IconButton), findsNWidgets(5));
    expect(tester.getSize(find.byType(PlayerActionBar)).width, 150);
  });

  testWidgets('showMore 跟随布局：移除「更多」后条带不再画那颗 ⋮', (tester) async {
    final tile = _FakeTile();
    final layout = resolvePlayerActions(
      host: PlayerHost.tile,
      availableWidth: double.infinity,
      canCloseTile: true,
    );
    final bar = layout.bar.where((e) => e.id != PlayerActionId.pick).toList();

    Widget build({required bool showMore}) {
      return MaterialApp(
        home: Scaffold(
          body: Center(
            child: PlayerActionBar(
              host: PlayerHost.tile,
              target: tile,
              page: tile,
              bar: bar,
              overflow: layout.overflow,
              hug: true,
              compact: true,
              showMore: showMore,
              onCloseTile: () {},
            ),
          ),
        ),
      );
    }

    await tester.pumpWidget(build(showMore: true));
    expect(find.byTooltip("更多"), findsOneWidget);

    await tester.pumpWidget(build(showMore: false));
    await tester.pump();
    expect(find.byTooltip("更多"), findsNothing);
    // 平铺件不受影响：少掉的只有 ⋮ 本身。
    expect(find.byType(IconButton), findsNWidgets(bar.length));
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
              placement: PlayerActionPlacement.top,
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

    Get.back();
    await tester.pump(const Duration(milliseconds: 400));
  });

  // 条带的结构承诺是「左簇贴左、右簇贴右、余量归中间那道空」（`Spacer` 的语义）。
  // 清晰度／线路包 `Flexible` 时漏了 `fit`：`Flexible` 默认 **tight**（等价 Expanded），
  // 于是两颗文字按钮和 `Spacer` 平分余量，右簇被顶到条带中段——作者 2026-10-03 手测
  // 就是报的这个（截图里音量／原画／线路1／全屏挤在中间，右边空一大片）。
  // 所以这里钉的是**位置**，不是「没溢出」（溢出由下面那条窄窗口用例钉）。
  testWidgets('宽窗口化条带：左簇贴左、右簇贴右，文字按钮不吃掉中间余量', (tester) async {
    final tile = _FakeTile();
    tile.currentQualityInfo.value = "原画";
    tile.currentLineInfo.value = "线路1";
    // 在播时最左颗是「暂停」；显式置位而不是靠默认 false，断言才真的检到翻面文案。
    tile.playingState.value = true;
    final layout = resolvePlayerActions(
      host: PlayerHost.windowed,
      availableWidth: 900,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 900,
              child: PlayerActionBar(
                host: PlayerHost.windowed,
                target: tile,
                page: tile,
                bar: layout.bar,
                overflow: layout.overflow,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    final barRect = tester.getRect(find.byType(PlayerActionBar));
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

  // 桌面条带（windowed 宿主）的收纳预算给清晰度／线路各 56px（`player_actions.dart`
  // 的 slotWidth），但 renderer 画的是 `Text(target.currentQualityInfo.value)`——宽度
  // 是内容驱动的：「原画(1080P)」这种标签实测就超 56，core 件更是无条件进 bar。
  // 于是 resolver 判「装得下」的窄窗口，真实排版会 RenderFlex 溢出——与格子那条
  // Task 9 量过并修掉的溢出是同一类 bug。用例复刻这个错位：按 resolver 判得下的
  // 宽度取清单（quality/line 留在 bar），再画进更窄的真实宿主里。
  testWidgets('窄窗口化条带含长清晰度／线路标签：文字件可收缩、不溢出', (tester) async {
    final tile = _FakeTile();
    tile.currentQualityInfo.value = "原画(1080P)";
    tile.currentLineInfo.value = "线路1备份备用";
    final layout = resolvePlayerActions(
      host: PlayerHost.windowed,
      availableWidth: 400,
    );
    expect(
      layout.bar.map((e) => e.id).toList(),
      containsAll(<PlayerActionId>[
        PlayerActionId.quality,
        PlayerActionId.line,
      ]),
      reason: '用例必须拿着 resolver 判「装得下」的那份清单（预算 56）',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            // 真实可用宽比 resolver 的预算窄：左簇+音量+全屏+⋮ 的固定 chrome
            // 加两颗长文字按钮在这宽度下排不下，必须靠收缩（ellipsis）兜住。
            child: SizedBox(
              width: 360,
              child: PlayerActionBar(
                host: PlayerHost.windowed,
                target: tile,
                page: tile,
                bar: layout.bar,
                overflow: layout.overflow,
              ),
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
      reason: '长文字按钮在窄窗口化条带里必须可收缩，不许 RenderFlex 溢出',
    );
    // 溢出断言不能因「两颗文字按钮根本没排出来」而空过。
    expect(find.byType(TextButton), findsNWidgets(2));
    // 收缩真的生效到省略号上：文字按钮的实宽小于其内容的固有宽。
    expect(
      tester.getSize(find.text("原画(1080P)")).width,
      lessThan(120),
      reason: '清晰度标签应被压缩（ellipsis），而不是按固有宽排出',
    );
  });

  testWidgets('清晰度／线路的文字按钮也有 tooltip：清晰度带 Q 键帽，线路纯文案', (tester) async {
    final tile = _FakeTile();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: PlayerActionBar(
              host: PlayerHost.windowed,
              target: tile,
              page: tile,
              bar: const [
                PlayerAction(id: PlayerActionId.quality, title: "清晰度"),
                PlayerAction(id: PlayerActionId.line, title: "线路"),
              ],
              overflow: const [],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final tooltips = tester.widgetList<Tooltip>(find.byType(Tooltip)).toList();
    expect(tooltips, hasLength(2), reason: '两颗文字按钮各有一枚 tooltip');
    // 清晰度有默认键 Q：走 richMessage（label + 键帽）；线路没有快捷键：纯 message。
    final quality = tooltips.singleWhere((t) => t.richMessage?.toPlainText().contains("切换清晰度") ?? false);
    expect(quality.richMessage, isNotNull);
    final line = tooltips.singleWhere((t) => t.message == "切换线路");
    expect(line.message, "切换线路");
  });

  testWidgets('fullscreen 臂产出的 Tooltip 带当前绑定键帽 F', (tester) async {
    final tile = _FakeTile();
    final w = buildPlayerActionItem(
      action: PlayerAction(
        id: PlayerActionId.fullscreenToggle,
        title: '全屏播放',
      ),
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
    expect(find.text('F'), findsOneWidget, reason: '键帽必须显示当前生效绑定的键（默认 fullscreen=F）');
  });

  testWidgets('danmakuSettings 臂（无快捷键）仍是纯 message', (tester) async {
    final tile = _FakeTile();
    final w = buildPlayerActionItem(
      action: PlayerAction(
        id: PlayerActionId.danmakuSettings,
        title: '弹幕设置',
      ),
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
    // 长按会走 invokePlayerAction → showScaleModeInfo → 底部抽屉（要 Get 的 context）。
    await tester.pumpWidget(GetMaterialApp(home: Scaffold(body: Center(child: w))));
    await tester.pump();

    await tester.longPress(find.byType(IconButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text("适应"), findsOneWidget, reason: '长按要展开完整列表');
    expect(tile.effectiveScaleMode, 2, reason: '长按只开列表，不能把档位也顺带切了');

    Get.back();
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
    await tester.pumpWidget(GetMaterialApp(home: Scaffold(body: Center(child: w))));
    await tester.pump();

    await tester.tap(find.byType(IconButton), buttons: kSecondaryButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text("适应"), findsOneWidget, reason: '桌面右键要展开完整列表');
    expect(tile.effectiveScaleMode, 2, reason: '右键只开列表，不能把档位也顺带切了');

    Get.back();
    await tester.pump(const Duration(milliseconds: 400));
  });
}
