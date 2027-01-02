import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/settings/player_layout_settings_page.dart';
import 'player_action_bar.dart';
import 'player_action_views.dart';
import 'player_actions.dart';
import 'player_glyphs.dart';
import 'player_osd_frame.dart';

class LivePlayerOsd extends StatefulWidget {
  const LivePlayerOsd(
      {super.key,
      required this.host,
      required this.page,
      required this.target,
      required this.onInteract,
      this.tileIndex,
      this.visible});
  final PlayerHost host;
  final LiveRoomController page, target;
  final int? tileIndex;
  final bool? visible;
  final VoidCallback onInteract;

  @override
  State<LivePlayerOsd> createState() => _LivePlayerOsdState();
}

class _LivePlayerOsdState extends State<LivePlayerOsd> {
  Rect? _bounds() {
    if (!mounted) return null;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _edit() async {
    if (!mounted) return;
    final page = widget.page;
    final target = widget.target;
    final host = widget.host;
    final tileIndex = widget.tileIndex;
    final renderer = itemsFor(widget, _edit);
    if (page.editingLayout.value) return;
    page.editingLayout.value = true;
    page.hideControlsTimer?.cancel();
    try {
      await showGeneralDialog<void>(
          context: context,
          barrierDismissible: false,
          barrierColor: AppPalette.transparent,
          transitionDuration: const Duration(milliseconds: 150),
          pageBuilder: (_, __, ___) => PlayerLayoutWorkbench(
              host: host, liveBounds: _bounds, liveItems: renderer, liveTarget: target, tileIndex: tileIndex));
    } finally {
      page.editingLayout.value = false;
      if (!page.isClosed && mounted) widget.onInteract();
    }
  }

  @override
  Widget build(BuildContext context) => Obx(() {
        final page = widget.page, target = widget.target, host = widget.host;
        final visible = !page.editingLayout.value &&
            (widget.visible ??
                (page.showControlsState.value && (host == PlayerHost.windowed || !page.lockControlsState.value)));
        final layout = AppSettingsController.instance.playerLayoutOverrideFor(host);
        final vertical = target.isVertical.value;
        final quality = target.hasMultipleQualities, line = target.hasMultipleLines;
        final label =
            widget.tileIndex == null ? null : '第${widget.tileIndex! + 1}路  ${target.detail.value?.userName ?? ""}';
        return IgnorePointer(
            ignoring: !visible,
            child: AnimatedOpacity(
                opacity: visible ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                child: PlayerOsdFrame(
                    host: host,
                    layout: layout,
                    timeShift: target.timeShift,
                    hasQuality: quality,
                    hasLine: line,
                    vertical: vertical,
                    tileLabel: label,
                    itemBuilder: itemsFor(widget, _edit))));
      });

  // 进入编辑后继续显示相同的播放状态、图标和读数，交互由操作台接管。
  static OsdItemBuilder itemsFor(LivePlayerOsd source, VoidCallback onCustomize) {
    final host = source.host, target = source.target, page = source.page, onInteract = source.onInteract;
    return (action, slot, m, resolved) {
      switch (action.id) {
        case PlayerActionId.back:
          return IconButton(
              tooltip: PlayerActionDispatcher.backLabel(host),
              iconSize: m.icon,
              icon: GlyphIcon(Glyphs.arrowBack, size: m.icon, color: AppPalette.white),
              onPressed: () {
                onInteract();
                PlayerActionDispatcher.back(host, page, target);
              });
        case PlayerActionId.title:
          return Align(alignment: Alignment.centerLeft, child: buildPlayerTitle(page));
        case PlayerActionId.more:
          return PlayerOverflowButton(
              host: host,
              target: target,
              page: page,
              overflow: resolved.overflow,
              menuItems: host == PlayerHost.windowed ? resolved.all : null,
              iconSize: m.icon,
              onInteract: onInteract,
              onCustomize: onCustomize);
        case PlayerActionId.pick when host == PlayerHost.tile:
          return FollowPickButton(
              target: target,
              iconSize: m.icon,
              icon: GlyphIcon(PlayerGlyphs.swapHoriz, size: m.icon, color: AppPalette.white),
              onOpened: onInteract);
        default:
          return buildPlayerActionItem(
              action: action,
              host: host,
              target: target,
              page: page,
              textStyle: action.id == PlayerActionId.quality || action.id == PlayerActionId.line
                  ? playerToolbarTextStyle()
                  : null,
              iconSize: m.icon,
              compact: m.compact,
              onInteract: onInteract);
      }
    };
  }
}
