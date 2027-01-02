import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_surfaces.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_views.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';
import 'package:simple_live_app/modules/live_room/player/player_glyphs.dart';
import 'package:simple_live_app/modules/live_room/player/player_tooltip.dart';
import 'package:simple_live_app/modules/live_room/player/player_volume_action.dart';
import 'package:simple_live_app/services/recording/recording_models.dart';
import 'package:simple_live_app/services/recording/recording_service.dart';
import 'package:simple_live_app/models/shortcut_binding.dart';
import 'package:simple_live_app/modules/settings/appstyle_settings/appstyle_setting_controller.dart';

/// 底栏按钮的文字样式。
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
      icon: GlyphIcon(Glyphs.more, size: iconSize, color: AppPalette.white),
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
Widget buildPlayerTitle(LiveRoomController page) {
  return Obx(() {
    final detail = page.detail.value;
    final text = detail == null ? "" : "${detail.title} - ${detail.userName}";
    return Text(
      text,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: AppPalette.white, fontSize: 16),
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
  switch (action.id) {
    case PlayerActionId.playPause:
      return Obx(() {
        final playing = target.playingState.value;
        return shortcutTooltip(
          label: playing ? '暂停' : '播放',
          shortcut: PlayerShortcut.playPause,
          child: IconButton(
            tooltip: null,
            iconSize: iconSize,
            icon: GlyphIcon(
              playing ? PlayerGlyphs.pause : PlayerGlyphs.play,
              size: iconSize,
              fill: 1,
              color: AppPalette.white,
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
      return Obx(
        () => shortcutTooltip(
          label: target.showDanmakuState.value ? '关闭弹幕' : '开启弹幕',
          shortcut: PlayerShortcut.danmakuToggle,
          child: IconButton(
            tooltip: null,
            iconSize: iconSize,
            icon: GlyphIcon(
              target.showDanmakuState.value ? PlayerGlyphs.danmakuOff : PlayerGlyphs.danmakuOn,
              size: iconSize,
              color: AppPalette.white,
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
        final labelFontSize = iconSize > 20 ? 15.0 : 13.0;
        final rawLabel = isQuality ? target.currentQualityInfo.value : target.currentLineInfo.value;
        final displayLabel = rawLabel.trim().isEmpty ? (isQuality ? '清晰度' : '线路') : rawLabel.trim();
        final summary = isQuality ? target.qualityLineLabel : target.currentLineInfo.value.trim();
        return shortcutTooltip(
          label: isQuality
              ? (summary.isEmpty ? '清晰度与线路' : '清晰度与线路 · $summary')
              : (summary.isEmpty ? '切换线路' : '切换线路 · $summary'),
          shortcut: shortcutForAction(action.id),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              onInteract?.call();
              invokePlayerAction(
                host: host,
                target: target,
                page: page,
                id: action.id,
                context: context,
              );
            },
            child: SizedBox(
              height: compact ? 30 : 36,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Center(
                  child: Text(
                    displayLabel,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: (textStyle ?? const TextStyle()).copyWith(
                      color: AppPalette.white,
                      fontSize: labelFontSize,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      });
    case PlayerActionId.scale:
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
            onLongPress: openList,
            onSecondaryTap: openList,
            child: IconButton(
              tooltip: null,
              iconSize: iconSize,
              icon: GlyphIcon(PlayerGlyphs.scale, size: iconSize, color: AppPalette.white),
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
        iconSize: iconSize,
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
            icon: GlyphIcon(PlayerGlyphs.smallWindow, size: iconSize, color: AppPalette.white),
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
      return Obx(() {
        final pip = page.smallWindowState.value;
        final full = page.fullScreenState.value;
        final showExit = full && !pip;
        final glyph = showExit ? PlayerGlyphs.fullscreenExit : PlayerGlyphs.fullscreen;
        return shortcutTooltip(
          label: showExit ? '退出全屏' : '全屏播放',
          shortcut: PlayerShortcut.fullscreen,
          child: IconButton(
            tooltip: null,
            iconSize: iconSize,
            icon: GlyphIcon(glyph, size: iconSize, color: AppPalette.white),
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
      return PlayerTooltip(
        message: action.title,
        child: IconButton(
          tooltip: null,
          iconSize: iconSize,
          icon: GlyphIcon(PlayerGlyphs.danmakuSettings, size: iconSize, color: AppPalette.white),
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
    case PlayerActionId.record:
      Widget buildRecordButton(RecordingSessionSnapshot? snap) {
        final isThisRecording = snap != null && snap.isRecordingTile(target.tileId);
        final isOtherRecording = snap != null && snap.isActive && !isThisRecording;
        final glyph = isThisRecording ? PlayerGlyphs.stopRecord : PlayerGlyphs.record;
        final color = isThisRecording
            ? const Color(0xFFFF4D4F)
            : isOtherRecording
                ? AppPalette.white54
                : AppPalette.white;
        final tooltip = isThisRecording
            ? '停止并保存（${snap.badgeLabel}）'
            : isOtherRecording
                ? '正在录制「${snap.target?.displayAnchor ?? ""}」'
                : '录制直播';
        return IconButton(
          tooltip: tooltip,
          iconSize: iconSize,
          icon: GlyphIcon(glyph, size: iconSize, color: color),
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
      }

      if (!Get.isRegistered<RecordingService>()) {
        return buildRecordButton(null);
      }
      final rec = RecordingService.instance;
      return Obx(() => buildRecordButton(rec.snapshot.value));
    default:
      return shortcutTooltip(
        label: action.title,
        shortcut: shortcutForAction(action.id),
        child: IconButton(
          tooltip: null,
          iconSize: iconSize,
          icon: GlyphIcon(
            PlayerGlyphs.glyphForAction(action.id),
            size: iconSize,
            color: AppPalette.white,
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
