import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/multi_play/multi_play_session.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_surfaces.dart';
import 'package:simple_live_app/modules/live_room/player/player_volume_action.dart';
import 'package:simple_live_app/services/recording/recording_service.dart';
import 'package:simple_live_app/widgets/app_popup_menu_item.dart';

/// 动作 id → 真实调用。
///
/// [target] 是这一路（窗口化/全屏＝页面主格，多开时＝聚焦格；格子＝本格），
/// [page] 恒是页面主格：窗口级动作（小窗、全屏、定时关闭）只能由它执行，
/// 四路各跑一份倒计时或直接 `exit(0)` 是不能接受的。
/// 窗口级旗标也只有 page 那份会被真正写入，判断状态同样读 page（见 smallWindow 分支）。
///
/// [host] 决定清单类弹层的容器形态（[usesRightPanelSurface]：窗口化底部抽屉、全屏右侧面板）。
void invokePlayerAction({
  required PlayerHost host,
  required LiveRoomController target,
  required LiveRoomController page,
  required PlayerActionId id,
  BuildContext? context,
}) {
  switch (id) {
    case PlayerActionId.playPause:
      // 与键盘 `Space` 同一个语义（`PlayerShortcut.playPause`）：读的是即时状态而不是
      // 按钮图标那份订阅值，避免图标与播放器真状态短暂不一致时反向切换。
      if (target.playbackPlaying) {
        target.playbackPause();
      } else {
        target.playbackPlay();
      }
    case PlayerActionId.refresh:
      target.refreshRoom();
    case PlayerActionId.danmakuToggle:
      // 与快捷键 `D`、移动端条带同一个入口：开关与居中提示都在 [toggleDanmaku] 里，
      // 按钮点下去也有「弹幕已开启／已关闭」的反馈（原先只有快捷键有）。
      target.toggleDanmaku();
    case PlayerActionId.danmakuSettings:
      // 桌面与多开格子显示按主播屏蔽面板，移动端单画面显示全局屏蔽设置页。
      showDanmakuSettings(
        target,
        perStreamerShield: AppSettingsController.isDesktop || host == PlayerHost.tile,
        context: context,
      );
    case PlayerActionId.screenshot:
      target.saveScreenshot();
    case PlayerActionId.record:
      target.toggleRecording(context: context);
    case PlayerActionId.quality:
      showQualitesInfo(target, context: context);
    case PlayerActionId.line:
      showLinesInfo(target, context: context);
    case PlayerActionId.scale:
      showScaleModeInfo(target, context: context);
    case PlayerActionId.smallWindow:
      // 移动端的小窗是系统 PiP（Android），不是桌面那套窗口级 smallWindow 状态：
      // 走 `enablePIP`，否则手机全屏顶栏那颗按钮会落进桌面的 `enterSmallWindow`
      // 空实现（平台门内什么都不做），看起来就是点了没反应。
      if (!AppSettingsController.isDesktop) {
        page.enablePIP();
        return;
      }
      // 小窗态下同一个位置的动作是「退出小窗」，由 renderer 换 title，这里只看状态。
      // WHY 旗标读 page 而不是 target：这两面旗标只被「调用的接收者」写
      // （enterFullScreen/exitFull/enterSmallWindow 写自己的，见
      // player_controller.dart:615/689/773/836），而多开下窗口级调用全走 page
      // （multi_play_tile.dart:93/241、live_room_page.dart:111），副格的旗标恒为
      // false。读 target 会恒走「进入」分支：退不出去，还会在已全屏时重跑
      // _captureNormalGeometry（player_controller.dart:631）把还原几何覆盖成满屏
      // 矩形。状态与调用同一个控制器，renderer 换 title 才用得上同一个读法。
      if (page.smallWindowState.value) {
        page.exitSmallWindow();
      } else {
        page.enterSmallWindow();
      }
    case PlayerActionId.fullscreenToggle:
      if (page.fullScreenState.value) {
        // 退出全屏只是把窗口收回常态，不是「换了一路」，所以焦点一律不动。
        page.exitFull();
      } else {
        // 双击/全屏那一路要先成为焦点，否则侧栏与音量权威跟着别的流走。
        // 走会话已有的 focusSlot 这条路，不在格子侧另造一套聚焦机制。
        final session = page.multiPlay;
        if (target != page) {
          final index = session.slots.indexOf(target);
          if (index >= 0) {
            session.focusSlot(index);
          }
        }
        page.enterFullScreen();
      }
    case PlayerActionId.debugInfo:
      showDebugInfoPanel(target, context: context);
    case PlayerActionId.autoExit:
      showAutoExitPanel(page, context: context);
    case PlayerActionId.share:
      target.share();
    case PlayerActionId.copyUrl:
      target.copyUrl();
    case PlayerActionId.openApp:
      target.openNaviteAPP();
    case PlayerActionId.pick:
      // 换台统一打开右侧关注面板（仅全屏与多开格可用）。
      showFollowUser(target, context: context);
    case PlayerActionId.volume:
      // 带浮层的锚定件由 renderer 直接画（见 actionableMenuItems），永远不进抽屉。
      // 这里保持 no-op：万一被误派发到非格子宿主，也绝不能拿 `VolumeTarget.tile`
      // 去改 `volumeFactor`——那会把「这一路系数」当成用户点的那个量。
      break;
    case PlayerActionId.muteTile:
      // `⋮` 抽屉里的一行，写的就是格子音量颗滑条绑的那个量（本路系数，不落盘）：
      // 静音＝系数 0，取消静音＝还原静音前的系数，两条入口共用同一个权威。
      // 桌面单播放那颗音量颗绑的是总音量，不走这里。
      // 居中提示也由同一条方法给出：多开格子的浮层已由 `MultiPlayTile` 挂上。
      VolumeTarget.tile(target).toggleMute();
    case PlayerActionId.title:
      // 标题是纯展示项，不进动作清单；真被误派发也什么都不做。
      break;
    case PlayerActionId.back:
      PlayerActionDispatcher.back(host, page, target);
    case PlayerActionId.more:
      // 「更多」按钮由 renderer 单独画，本身不派发动作。
      break;
  }
}

/// 音量需要播放器内的滑块锚点。
List<PlayerAction> actionableMenuItems(List<PlayerAction> items) {
  return items.where((item) => item.id != PlayerActionId.volume).toList();
}

typedef _ActionMenuEntry = ({IconData icon, String title, VoidCallback onTap});

/// `⋮` 的内容：按清单顺序列出「图标 + 标题」，容器由调用方给。
///
/// [rightPanel]＝true 开右侧面板（全屏／小窗／格子），false 开底部抽屉（窗口化／触屏）。
/// 判据与清单类弹层同一份（`usesRightPanelSurface`），
/// 别在这里再问一次平台。移动端单画面/多开格子同样走这里，容器由判据统一给。
///
/// [items] 允许直接把 resolver 的 `layout.overflow` 递进来，所以行先过
/// [actionableMenuItems]（滤由它一处定义，与条带那颗 `⋮` 的可见性同源）。
/// 滤完为空则整颗 `⋮` 不弹，避免只有头的空容器。
void showActionMenu({
  required String title,
  required List<PlayerAction> items,
  required bool rightPanel,
  required void Function(PlayerActionId) onSelect,
  VoidCallback? onCustomize,
  double? matchWidth,
  double? bottomSheetMaxHeight,
}) {
  final rows = actionableMenuItems(items);
  if (rows.isEmpty && onCustomize == null) {
    return;
  }
  // 这些动作的目标也是右侧面板：不先收起，交给 keepSingle 原地换内容（先 hide 再 show 会竞态）。
  const directPanelActions = {
    PlayerActionId.quality,
    PlayerActionId.line,
    PlayerActionId.danmakuSettings,
    PlayerActionId.scale,
    PlayerActionId.pick,
    PlayerActionId.debugInfo,
  };
  Future<void> dismissThen(VoidCallback action) async {
    if (rightPanel) {
      await Utils.hideRightDialogAsync();
    } else {
      Get.back();
    }
    action();
  }

  final entries = <_ActionMenuEntry>[
    if (onCustomize != null)
      (
        icon: Icons.dashboard_customize_outlined,
        title: '自定义 OSC',
        onTap: () => dismissThen(onCustomize),
      ),
    for (final item in rows)
      (
        icon: playerActionIcon(item.id),
        title: item.title,
        onTap: () {
          if (rightPanel && directPanelActions.contains(item.id)) {
            onSelect(item.id);
          } else {
            dismissThen(() => onSelect(item.id));
          }
        },
      ),
  ];
  if (rightPanel) {
    final list = ListView(
      padding: EdgeInsets.zero,
      children: [
        for (final entry in entries)
          ListTile(
            leading: Icon(entry.icon),
            title: Text(entry.title),
            onTap: entry.onTap,
          ),
      ],
    );
    Utils.showRightDialog(title: title, matchWidth: matchWidth, child: list);
    return;
  }
  Utils.showBottomSheet(
    title: title,
    maxHeight: bottomSheetMaxHeight,
    child: _ActionMenuBottomSheetBody(entries: entries),
  );
}

class _ActionMenuBottomSheetBody extends StatelessWidget {
  const _ActionMenuBottomSheetBody({required this.entries});

  final List<_ActionMenuEntry> entries;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = Utils.isCompactBottomSheetOf(context);
        final scaledBody = MediaQuery.textScalerOf(context).scale(14);
        final useTwoColumns = compact && scaledBody <= 22 && constraints.maxWidth >= 420 && entries.length >= 2;
        if (!useTwoColumns) {
          return ListView.builder(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            itemCount: entries.length,
            itemBuilder: (context, index) {
              final entry = entries[index];
              return ListTile(
                shape: const RoundedRectangleBorder(
                  borderRadius: M3EShape.radiusLarge,
                ),
                leading: Icon(entry.icon),
                title: Text(entry.title),
                onTap: entry.onTap,
              );
            },
          );
        }

        final rowCount = (entries.length + 1) ~/ 2;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var row = 0; row < rowCount; row++) ...[
                if (row > 0) const SizedBox(height: 2),
                Row(
                  children: [
                    Expanded(child: _buildCompactTile(entries[row * 2])),
                    const SizedBox(width: 4),
                    Expanded(
                      child: row * 2 + 1 < entries.length
                          ? _buildCompactTile(entries[row * 2 + 1])
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildCompactTile(_ActionMenuEntry entry) {
    return ListTile(
      shape: const RoundedRectangleBorder(borderRadius: M3EShape.radiusLarge),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      horizontalTitleGap: 10,
      leading: Icon(entry.icon, size: 20),
      title: Text(entry.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      onTap: entry.onTap,
    );
  }
}

/// 动作 → 图标表，条带与 `⋮` 抽屉共用同一份：同一个动作在两个宿主里要长一样。
/// 弹幕开关在条带里由 renderer 换成 asset 的 `ImageIcon`，与本表无关。
IconData playerActionIcon(PlayerActionId id) {
  return switch (id) {
    // 抽屉里是静态行：显示「播放/暂停」这一对动作的通用图标，翻面留给条带 renderer。
    PlayerActionId.playPause => Icons.play_arrow,
    PlayerActionId.refresh => Icons.refresh,
    PlayerActionId.danmakuToggle => Icons.chat_bubble_outline,
    PlayerActionId.danmakuSettings => Icons.tune,
    PlayerActionId.screenshot => Icons.camera_alt_outlined,
    PlayerActionId.record => Icons.fiber_manual_record_outlined,
    PlayerActionId.pick => Icons.playlist_play,
    PlayerActionId.quality => Icons.high_quality,
    PlayerActionId.line => Icons.switch_video_outlined,
    PlayerActionId.scale => Icons.aspect_ratio_outlined,
    PlayerActionId.smallWindow => Icons.picture_in_picture,
    PlayerActionId.fullscreenToggle => Icons.fullscreen,
    PlayerActionId.debugInfo => Icons.info_outline_rounded,
    PlayerActionId.autoExit => Icons.timer_outlined,
    PlayerActionId.share => Icons.share,
    PlayerActionId.copyUrl => Icons.copy,
    PlayerActionId.openApp => Icons.open_in_new,
    PlayerActionId.volume => Icons.volume_up,
    PlayerActionId.muteTile => Icons.volume_off,
    PlayerActionId.title => Icons.title,
    PlayerActionId.back => Icons.arrow_back,
    PlayerActionId.more => Icons.more_horiz,
  };
}

/// 换台：把**多开网格里的某一格**换成关注列表里另一个正在直播的直播间。
///
/// 只有格子用它——格子没有「屏幕右侧」可用（一块 400 宽的面板从屏幕右边弹出来，
/// 看不出在换哪一格），锚定在 ▾ 上的小列表才是它该有的形态。全屏的换台走
/// 右侧面板（`showFollowUser`，见 `invokePlayerAction` 的 pick 分支）；窗口化没有这颗。
///
/// 数据源就是 `MultiPlaySession.buildSwitchEntries()`——非多开时它的 slots 只有页面主格
/// 自己，所以单画面也能直接用同一个列表，`playingSlot >= 0` 即「已在本会话里播」。
/// 换台走 `replaceTileRoom`：它在单画面下等价于 `resetRoom`（主格也在自己的 slots 里），
/// 命中别的格子时只把焦点移过去，不建第二个实例。
///
/// 菜单开着时 [onOpened] 要把网格的自动隐藏倒计时续上；宿主侧必须常挂这个按钮
/// （`IgnorePointer` + 淡出），否则 `showButtonMenu` 的 `.then` 会因 unmount 丢掉选中结果。
class FollowPickButton extends StatelessWidget {
  const FollowPickButton({
    super.key,
    required this.target,
    required this.icon,
    this.style,
    this.iconSize,
    this.tooltip = "换台",
    this.onOpened,
  });

  final LiveRoomController target;
  final Widget icon;
  final ButtonStyle? style;
  final double? iconSize;
  final String tooltip;
  final VoidCallback? onOpened;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<FollowUser>(
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      iconSize: iconSize,
      style: style,
      icon: icon,
      onOpened: onOpened,
      itemBuilder: (context) =>
          // 在菜单打开时才扫关注列表：放在 build 里，四格每帧都要扫一遍
          followPickMenuItems(target.multiPlay.buildSwitchEntries()),
      onSelected: (user) => pickFollowUser(target, user),
    );
  }
}

/// 换台菜单项构造器，供多开格子的 ▾ 按钮与移动端长按格子共用。
/// 移动端长按直接使用 `showMenu` 而非 `PopupMenuButton.showButtonMenu`，
/// 避免 StatelessWidget 重建导致弹出菜单状态卸载而丢失回调。
List<PopupMenuEntry<FollowUser>> followPickMenuItems(
  List<MultiPlaySwitchEntry> entries,
) {
  if (entries.isEmpty) {
    return const [
      AppPopupMenuItem<FollowUser>(
        enabled: false,
        child: SizedBox(width: 220, child: Text("关注列表里没有正在直播的主播")),
      ),
    ];
  }
  return [
    for (final entry in entries)
      AppPopupMenuItem<FollowUser>(
        value: entry.user,
        // 定宽：菜单容器宽度可能是无界的，Expanded 撞上无界约束会直接报错
        child: SizedBox(
          width: 220,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  entry.user.userName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                entry.platform,
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
              if (entry.isPlaying) ...[
                const SizedBox(width: 6),
                const Text("在播", style: TextStyle(fontSize: 12)),
              ],
            ],
          ),
        ),
      ),
  ];
}

/// 长按格子开的换台菜单：内容与 ▾ 同一份，锚点就是长按那一点。
Future<FollowUser?> showFollowPickMenu({
  required BuildContext context,
  required Offset position,
  required List<MultiPlaySwitchEntry> entries,
}) {
  return showMenu<FollowUser>(
    context: context,
    position: RelativeRect.fromLTRB(
      position.dx,
      position.dy,
      position.dx,
      position.dy,
    ),
    items: followPickMenuItems(entries),
  );
}

/// 选中一路之后真正换台。▾ 与长按两条开法共用。
///
/// 走 `replaceTileRoom`：单画面下它等价于 `resetRoom`（主格也在自己的 slots 里），
/// 命中别的格子时只把焦点移过去，不建第二个实例。
void pickFollowUser(LiveRoomController target, FollowUser user) {
  final site = Sites.allSites[user.siteId];
  if (site == null) {
    return;
  }
  target.multiPlay.confirmAndReplaceTileRoom(target, site, user.roomId);
}

abstract final class PlayerActionDispatcher {
  static String backLabel(PlayerHost host) => switch (host) {
        PlayerHost.windowed => '返回',
        PlayerHost.fullscreen => '退出全屏',
        PlayerHost.smallWindow => '退出小窗',
        PlayerHost.tile => '关闭这一路',
      };

  static void back(
    PlayerHost host,
    LiveRoomController page,
    LiveRoomController target,
  ) {
    switch (host) {
      case PlayerHost.windowed:
        final rec = Get.isRegistered<RecordingService>() ? RecordingService.instance : null;
        if (rec != null && rec.affectsAnyTile(page.multiPlay.slots.map((s) => s.tileId))) {
          page.confirmStopRecordingIfActive(reasonHint: '退出直播间前需要停止录制并保存当前分段。').then((ok) {
            if (ok) Utils.appBack();
          });
          return;
        }
        Utils.appBack();
      case PlayerHost.fullscreen:
        page.exitFull();
      case PlayerHost.smallWindow:
        page.exitSmallWindow();
      case PlayerHost.tile:
        page.multiPlay.confirmAndRemoveTile(target);
    }
  }
}
