import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_surfaces.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_views.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';
import 'package:simple_live_app/modules/live_room/player/player_tooltip.dart';
import 'package:simple_live_app/modules/live_room/player/player_volume_action.dart';
import 'package:simple_live_app/services/recording/recording_service.dart';
import 'package:simple_live_app/models/shortcut_binding.dart';
import 'package:simple_live_app/modules/settings/appstyle_settings/appstyle_setting_controller.dart';

/// 四区共用的图标按钮样式。
final ButtonStyle _iconStyleBase = IconButton.styleFrom(
  padding: EdgeInsets.zero,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  foregroundColor: Colors.white,
);

/// 桌面按钮最小尺寸。
const Size _kDesktopButtonSize = Size(36, 36);

/// 紧凑按钮最小尺寸，实际热区由外层分区分配。
const Size _kCompactButtonSize = Size(30, 30);

/// 同一份底版按密度派生出按钮样式：只 merge 最小尺寸，其余属性两档共用。
ButtonStyle _iconStyleFor({required bool compact}) => _iconStyleBase.merge(
      ButtonStyle(
        minimumSize: WidgetStatePropertyAll<Size?>(
          compact ? _kCompactButtonSize : _kDesktopButtonSize,
        ),
      ),
    );

ButtonStyle playerActionIconStyle({bool compact = false}) => _iconStyleFor(compact: compact);

/// 底栏按钮的文字样式。
///
/// ⚠️ 必须自己带上字族：`TextButton.styleFrom(textStyle: …)` 在 Flutter 里的取值是
/// `widgetStyle ?? themeStyle ?? defaultStyle`——**取第一个非空、不做合并**
/// （见 `ButtonStyleButton.effectiveValue`）。所以只写 `TextStyle(fontSize: 14)` 会让
/// 按钮文字丢掉设置里选的字体、退回系统默认字体，跟同屏其他文字对不上。
/// 页面里的底栏曾经各写一份这个 getter，跨不了库（私有 getter 别人 import 不到），
/// 于是提到这里当公共 helper，条带／顶栏／页面三处共用一个来源。
TextStyle playerToolbarTextStyle() => TextStyle(
      fontSize: 14,
      fontFamily: AppStyleSettingController.instance.curFontName.value,
    );

/// 四个宿主都在右上角提供「更多」菜单。
class PlayerOverflowButton extends StatelessWidget {
  const PlayerOverflowButton({
    super.key,
    required this.host,
    required this.target,
    required this.page,
    required this.overflow,
    required this.buttonStyle,
    this.menuItems,
    this.onCustomize,
    this.iconSize = 24,
    this.onInteract,
  });

  final PlayerHost host;
  final LiveRoomController target;
  final LiveRoomController page;
  final List<PlayerAction> overflow;

  /// `⋮` 里列出的清单，null＝[overflow]。
  final List<PlayerAction>? menuItems;

  final ButtonStyle buttonStyle;
  final double? iconSize;
  final VoidCallback? onInteract;
  final VoidCallback? onCustomize;

  @override
  Widget build(BuildContext context) {
    final items = menuItems ?? overflow;
    final rows = actionableMenuItems(items);
    if (rows.isEmpty && onCustomize == null) {
      return const SizedBox.shrink();
    }
    return IconButton(
      tooltip: "更多",
      iconSize: iconSize,
      style: buttonStyle,
      icon: const Icon(Icons.more_horiz, color: Colors.white),
      onPressed: () {
        onInteract?.call();
        final layout = liveRoomPanelLayoutOf(page, context: context);
        showActionMenu(
          title: '更多',
          onCustomize: onCustomize,
          items: items,
          rightPanel: layout.useRightPanel,
          matchWidth: layout.rightPanelMatchWidth,
          bottomSheetMaxHeight: layout.bottomSheetMaxHeight,
          onSelect: (id) => invokePlayerAction(
            host: host,
            target: target,
            page: page,
            id: id,
            context: context,
          ),
        );
      },
    );
  }
}

/// 左上角的播放标题（`标题 - 主播名`），宽度由顶栏剩余空间决定。
///
/// 标题是布局项而不是可派发动作：没有 tooltip、没有点击行为，也不进 `⋮`。
/// 省略号必须留在文字本身上——窗口变窄时让它先收缩，右上的图标簇与 `⋮` 不能被挤掉。
Widget buildPlayerTitle(LiveRoomController page) {
  return Obx(() {
    final detail = page.detail.value;
    final text = detail == null ? "" : "${detail.title} - ${detail.userName}";
    return Text(
      text,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: Colors.white, fontSize: 16),
    );
  });
}

Widget buildPlayerActionItem({
  required PlayerAction action,
  required PlayerHost host,
  required LiveRoomController target,
  required LiveRoomController page,
  required TextStyle? textStyle,
  double iconSize = 24,
  bool compact = false,
  VoidCallback? onInteract,
  BuildContext? context,
}) {
  // 按钮 chrome 只由密度派生一份（底版共用，见 _iconStyleFor）；顶栏调用点不传
  // compact，拿到的就是桌面 36×36，与条带同形。
  final buttonStyle = _iconStyleFor(compact: compact);
  switch (action.id) {
    case PlayerActionId.playPause:
      // 图标与文案都跟着播放状态翻面；订阅走 controller 从 `player.stream.playing`
      // 镜像出来的 Rx（`player.state.playing` 本身不是 observable）。
      return Obx(() {
        final playing = target.playingState.value;
        return shortcutTooltip(
          label: playing ? '暂停' : '播放',
          shortcut: PlayerShortcut.playPause,
          child: IconButton(
            tooltip: null,
            iconSize: iconSize,
            style: buttonStyle,
            // 桌面条带沿用项目图标族（Remix）；格子胶囊用 Material 表，与其它
            // tile 动作同形。tile 宿主里这颗是 menuOnly，只影响单独构造的用例。
            icon: Icon(
              host == PlayerHost.tile
                  ? (playing ? Icons.pause : Icons.play_arrow)
                  : (playing ? Remix.pause_fill : Remix.play_fill),
              color: Colors.white,
            ),
            onPressed: () {
              onInteract?.call();
              invokePlayerAction(
                host: host,
                target: target,
                page: page,
                id: action.id,
                context: context,
              );
            },
          ),
        );
      });
    case PlayerActionId.danmakuToggle:
      // 开／关两个 asset 图标，是「状态」而不是「动作名」，所以不能收进 ⋮ 用通用图标。
      return Obx(
        () => shortcutTooltip(
          label: target.showDanmakuState.value ? '关闭弹幕' : '开启弹幕',
          shortcut: PlayerShortcut.danmakuToggle,
          child: IconButton(
            tooltip: null,
            iconSize: iconSize,
            style: buttonStyle,
            icon: ImageIcon(
              AssetImage(
                target.showDanmakuState.value
                    ? 'assets/icons/icon_danmaku_close.png'
                    : 'assets/icons/icon_danmaku_open.png',
              ),
              size: iconSize,
              color: Colors.white,
            ),
            onPressed: () => invokePlayerAction(
              host: host,
              target: target,
              page: page,
              id: action.id,
              context: context,
            ),
          ),
        ),
      );
    case PlayerActionId.quality:
    case PlayerActionId.line:
      final isQuality = action.id == PlayerActionId.quality;
      return Obx(() {
        // 字号随宿主尺寸定（条带 24 用 15，胶囊小图标用 13），颜色固定白。
        final labelFontSize = iconSize > 20 ? 15.0 : 13.0;
        final rawLabel = isQuality ? target.currentQualityInfo.value : target.currentLineInfo.value;
        final displayLabel = rawLabel.trim().isEmpty ? (isQuality ? '清晰度' : '线路') : rawLabel.trim();
        final summary = isQuality ? target.qualityLineLabel : target.currentLineInfo.value.trim();
        return shortcutTooltip(
          label: isQuality
              ? (summary.isEmpty ? '清晰度与线路' : '清晰度与线路 · $summary')
              : (summary.isEmpty ? '切换线路' : '切换线路 · $summary'),
          // 清晰度有默认键 `Q`（键帽由 shortcutTooltip 画）；线路没有快捷键。
          shortcut: shortcutForAction(action.id),
          child: TextButton(
            style: TextButton.styleFrom(
              textStyle: textStyle,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              minimumSize: Size(0, compact ? 30 : 36),
            ),
            onPressed: () {
              onInteract?.call();
              invokePlayerAction(
                host: host,
                target: target,
                page: page,
                id: action.id,
                context: context,
              );
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 合并入口只展示当前主读数，完整清晰度与线路摘要放到 tooltip。
                // 继续塞「原画 · 线路1」会在 80px 槽位内退化成「原画 ...」。
                Flexible(
                  child: Text(
                    displayLabel,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: (textStyle ?? const TextStyle()).copyWith(
                      color: Colors.white,
                      fontSize: labelFontSize,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: iconSize > 20 ? 18 : 16,
                  color: const Color(0xD9FFFFFF),
                ),
              ],
            ),
          ),
        );
      });
    case PlayerActionId.scale:
      // 单击＝在六档里循环（一次操作换一档），长按／右键＝展开原来那份完整列表。
      // 单击**不走** `invokePlayerAction(scale)`：那条臂是「开列表」，正是这次
      // 要省掉的那一步。
      void openList() {
        onInteract?.call();
        invokePlayerAction(
          host: host,
          target: target,
          page: page,
          id: action.id,
          context: context,
        );
      }

      return Obx(
        () => shortcutTooltip(
          label: "画面尺寸：${LiveRoomController.scaleModeLabel(target.effectiveScaleMode)}"
              "（单击切换，长按/右键选择）",
          shortcut: shortcutForAction(action.id),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            // 长按赢下竞技场后内层 IconButton 的 tap 会被取消，不会顺带循环一档。
            onLongPress: openList,
            // 桌面右键＝长按（项目内一致的桌面习惯：关注页右键预览等）。
            // 触摸设备没有次要点击，这一项不参与。
            onSecondaryTap: openList,
            child: IconButton(
              tooltip: null,
              iconSize: iconSize,
              style: buttonStyle,
              icon: Icon(playerActionIcon(action.id), color: Colors.white),
              onPressed: () {
                onInteract?.call();
                target.cycleScaleMode();
              },
            ),
          ),
        ),
      );
    case PlayerActionId.volume:
      return VolumeActionWidget(
        target: host == PlayerHost.tile ? VolumeTarget.tile(target) : VolumeTarget.master(page),
        style: buttonStyle,
        iconSize: iconSize,
        // 触屏没有 hover，滑条只能由点击开；静音改走 `⋮` 里的 muteTile。
        isTouch: !AppSettingsController.isDesktop,
        onInteract: onInteract,
      );
    case PlayerActionId.smallWindow:
      return Obx(
        () => shortcutTooltip(
          label: page.smallWindowState.value ? '退出小窗' : action.title,
          shortcut: PlayerShortcut.smallWindow,
          child: IconButton(
            tooltip: null,
            iconSize: iconSize,
            style: buttonStyle,
            icon: const Icon(Icons.picture_in_picture, color: Colors.white),
            onPressed: () => invokePlayerAction(
              host: host,
              target: target,
              page: page,
              id: action.id,
              context: context,
            ),
          ),
        ),
      );
    case PlayerActionId.fullscreenToggle:
      // 小窗态下 fullScreenState 为真，此处直接进入全屏而非调用通用 toggle 退出小窗。
      return Obx(() {
        final pip = page.smallWindowState.value;
        final full = page.fullScreenState.value;
        final showExit = full && !pip;
        // 桌面条带使用 Remix 图标，多开格子胶囊使用 Material 图标。
        final iconData = host == PlayerHost.tile
            ? (showExit ? Icons.fullscreen_exit : Icons.fullscreen)
            : (showExit ? Remix.fullscreen_exit_fill : Remix.fullscreen_line);
        return shortcutTooltip(
          label: showExit ? '退出全屏' : '全屏播放',
          shortcut: PlayerShortcut.fullscreen,
          child: IconButton(
            tooltip: null,
            iconSize: iconSize,
            style: buttonStyle,
            icon: Icon(iconData, color: Colors.white),
            onPressed: () {
              onInteract?.call();
              if (pip) {
                page.enterFullScreen();
              } else {
                invokePlayerAction(
                  host: host,
                  target: target,
                  page: page,
                  id: action.id,
                  context: context,
                );
              }
            },
          ),
        );
      });
    case PlayerActionId.danmakuSettings:
      // 桌面条带使用自定义弹幕设置资源图标，抽屉列表项统一走 playerActionIcon。
      return IconButton(
        tooltip: action.title,
        iconSize: iconSize,
        style: buttonStyle,
        icon: ImageIcon(
          const AssetImage('assets/icons/icon_danmaku_setting.png'),
          size: iconSize,
          color: Colors.white,
        ),
        onPressed: () {
          onInteract?.call();
          invokePlayerAction(
            host: host,
            target: target,
            page: page,
            id: action.id,
            context: context,
          );
        },
      );
    case PlayerActionId.record:
      return Obx(() {
        final rec = Get.isRegistered<RecordingService>() ? RecordingService.instance : null;
        final snap = rec?.snapshot.value;
        final isThisRecording = snap != null && snap.isRecordingTile(target.tileId);
        final isOtherRecording = snap != null && snap.isActive && !isThisRecording;
        final icon = isThisRecording
            ? Icons.stop_circle_rounded
            : isOtherRecording
                ? Icons.fiber_manual_record_outlined
                : Icons.fiber_manual_record_rounded;
        final color = isThisRecording
            ? const Color(0xFFFF4D4F)
            : isOtherRecording
                ? Colors.white54
                : Colors.white;
        final tooltip = isThisRecording
            ? '停止并保存（${snap.badgeLabel}）'
            : isOtherRecording
                ? '正在录制「${snap.target?.displayAnchor ?? ""}」'
                : '录制直播';
        return IconButton(
          tooltip: tooltip,
          iconSize: iconSize,
          style: buttonStyle,
          icon: Icon(icon, color: color),
          onPressed: () {
            onInteract?.call();
            invokePlayerAction(
              host: host,
              target: target,
              page: page,
              id: action.id,
              context: context,
            );
          },
        );
      });
    default:
      return shortcutTooltip(
        label: action.title,
        shortcut: shortcutForAction(action.id),
        child: IconButton(
          tooltip: null,
          iconSize: iconSize,
          style: buttonStyle,
          // 桌面条带中刷新与换台使用 Remix 图标，其余与多开格子统一走 playerActionIcon。
          icon: Icon(
            host == PlayerHost.tile
                ? playerActionIcon(action.id)
                : switch (action.id) {
                    PlayerActionId.refresh => Remix.refresh_line,
                    PlayerActionId.pick => Remix.play_list_2_line,
                    _ => playerActionIcon(action.id),
                  },
            color: Colors.white,
          ),
          onPressed: () {
            onInteract?.call();
            invokePlayerAction(
              host: host,
              target: target,
              page: page,
              id: action.id,
              context: context,
            );
          },
        ),
      );
  }
}
