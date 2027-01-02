import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/services/playback/system_playback_hud.dart';
import 'package:simple_live_app/widgets/horizontal_edge_fade.dart';
import 'live_time_shift.dart';
import 'live_time_shift_bar.dart';
import 'player_actions.dart';
import 'player_layout.dart';

class PlayerOsdMetrics {
  PlayerOsdMetrics(Size size, PlayerHost host, bool touch, double scale)
      : compact = playerHostSpec(host).compact || size.width < 480 || size.height < 300,
        tiny = size.width < 300 || size.height < 160,
        textScale = scale,
        isTouch = touch,
        height = size.height;
  final bool compact, tiny, isTouch;
  final double textScale, height;
  double get edge => tiny
      ? 4
      : compact
          ? 8
          : 12;
  double get icon => tiny
      ? 18
      : compact
          ? 20
          : 24;
  double get button => isTouch
      ? (compact || tiny ? 40 : 48)
      : (tiny
          ? 30
          : compact
              ? 36
              : 40);
  double get row => math.min(height / 2, (tiny || compact) ? 36.0 : math.max(button, 48.0));
  double get label => math.max(button, (compact ? 62 : 80) * textScale.clamp(1, 1.6));
}

typedef OsdItemBuilder = Widget Function(
    PlayerAction action, PlayerLayoutSlot slot, PlayerOsdMetrics metrics, PlayerActionLayout resolved);
typedef OsdRegionBuilder = Widget Function(PlayerLayoutSlot slot, Widget child);

/// 播放和编辑共用四区、尺寸、溢出策略，编辑器只替换按钮的交互。
class PlayerOsdFrame extends StatelessWidget {
  const PlayerOsdFrame(
      {super.key,
      required this.host,
      required this.layout,
      required this.itemBuilder,
      this.regionBuilder,
      this.touchInput,
      this.systemHud,
      this.timeShift,
      this.hasQuality = true,
      this.hasLine = true,
      this.vertical = false,
      this.tileLabel});
  final PlayerHost host;
  final PlayerLayoutOverride? layout;
  final OsdItemBuilder itemBuilder;
  final OsdRegionBuilder? regionBuilder;
  final bool? touchInput;
  final bool? systemHud;
  final LiveTimeShiftController? timeShift;
  final bool hasQuality, hasLine, vertical;
  final String? tileLabel;

  @override
  Widget build(BuildContext context) {
    final override = systemHud;
    if (override != null) {
      return _buildFrame(context, override);
    }
    return ValueListenableBuilder<bool>(
      valueListenable: SystemPlaybackHud.active,
      builder: (context, active, _) => _buildFrame(context, active),
    );
  }

  Widget _buildFrame(BuildContext context, bool systemHud) => LayoutBuilder(builder: (context, c) {
        final touch = touchInput ?? !AppSettingsController.isDesktop;
        final metrics = PlayerOsdMetrics(c.biggest, host, touch, MediaQuery.textScalerOf(context).scale(14) / 14);
        final edge = math.min(c.maxWidth / 2, metrics.edge);
        final width = c.maxWidth - edge * 2;
        final raw = resolvePlayerActions(
            host: host,
            availableWidth: width,
            isTouch: touch,
            buttonWidth: metrics.button,
            labelWidth: metrics.label,
            hasQuality: hasQuality,
            hasLine: hasLine,
            canSmallWindow: !touch || Platform.isAndroid,
            isVertical: vertical,
            customLayout: layout);
        final resolved = systemHud
            ? _withoutActions(
                raw,
                SystemPlaybackHud.hostOwnedActions.isEmpty
                    ? const {PlayerActionId.playPause}
                    : SystemPlaybackHud.hostOwnedActions)
            : raw;
        final height = c.maxHeight;
        final guardLimit = math.max(0.0, height - metrics.row * 2);
        var topGuard = SystemPlaybackHud.topGuard(height, enabled: systemHud);
        var bottomGuard = SystemPlaybackHud.bottomGuard(height, enabled: systemHud);
        final requested = topGuard + bottomGuard;
        if (requested > guardLimit && requested > 0) {
          final scale = guardLimit / requested;
          topGuard *= scale;
          bottomGuard *= scale;
        }
        final regions = {
          PlayerLayoutSlot.topLeft: resolved.topLeft,
          PlayerLayoutSlot.topRight: [...resolved.topBar, if (resolved.showMore) kPlayerMoreAction],
          PlayerLayoutSlot.barLeft: resolved.bar.where((a) => !a.rightSide).toList(),
          PlayerLayoutSlot.barRight: resolved.bar.where((a) => a.rightSide).toList(),
        };
        double extent(PlayerAction a) => switch (a.id) {
              PlayerActionId.title => 0,
              PlayerActionId.more || PlayerActionId.back => metrics.button,
              _ => a.slotWidth,
            };
        Widget region(PlayerLayoutSlot slot, double w) {
          final actions = regions[slot]!;
          final right = slot == PlayerLayoutSlot.topRight || slot == PlayerLayoutSlot.barRight;
          final used = actions.fold<double>(0, (sum, a) => sum + extent(a));
          final titleSpace = math.max(0.0, w - used);
          final row = Row(mainAxisSize: MainAxisSize.min, children: [
            for (final a in actions)
              if (a.id != PlayerActionId.title || titleSpace > 0)
                SizedBox(
                    width: a.id == PlayerActionId.title ? titleSpace : extent(a),
                    height: metrics.row,
                    child: itemBuilder(a, slot, metrics, resolved)),
          ]);
          final content = used > w
              ? HorizontalEdgeFade(
                  fadeExtent: 10,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: right,
                    child: row,
                  ),
                )
              : Align(alignment: right ? Alignment.centerRight : Alignment.centerLeft, child: row);
          return SizedBox(width: w, height: metrics.row, child: regionBuilder?.call(slot, content) ?? content);
        }

        Widget strip(
          PlayerLayoutSlot left,
          PlayerLayoutSlot right,
          bool top, {
          bool decorated = true,
          bool horizontalPadding = true,
        }) {
          double need(PlayerLayoutSlot s) => regions[s]!.fold<double>(0, (sum, a) => sum + extent(a));
          final l = need(left), r = need(right);
          // 空白由两侧共享，标题可伸展。无需将两组按钮强行限制在一半宽度。
          final double leftWidth;
          if (l + r <= width) {
            leftWidth = regions[left]!.contains(kPlayerTitleAction) ? width - r : l + (width - l - r) / 2;
          } else {
            leftWidth = math.min(l, math.max(width - r, width / 2));
          }
          if (regionBuilder == null && regions[left]!.isEmpty && regions[right]!.isEmpty) {
            return const SizedBox.shrink();
          }
          final content = Padding(
              padding: horizontalPadding ? EdgeInsets.symmetric(horizontal: edge) : EdgeInsets.zero,
              child: Row(children: [
                region(left, leftWidth),
                region(right, width - leftWidth),
              ]));
          if (!decorated) return content;
          return DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: top ? Alignment.topCenter : Alignment.bottomCenter,
                  end: top ? Alignment.bottomCenter : Alignment.topCenter,
                  colors: const [AppPalette.black87, AppPalette.transparent],
                ),
              ),
              child: content);
        }

        Widget bottomStrip() => strip(
              PlayerLayoutSlot.barLeft,
              PlayerLayoutSlot.barRight,
              false,
              decorated: timeShift == null,
              horizontalPadding: timeShift == null,
            );
        final bottom = timeShift == null
            ? bottomStrip()
            : LiveTimeShiftBar(
                controller: timeShift!,
                host: host,
                dense: metrics.compact,
                padding: EdgeInsets.symmetric(horizontal: edge),
                child: bottomStrip(),
              );

        return Stack(fit: StackFit.expand, children: [
          Positioned(
              left: 0,
              right: 0,
              top: topGuard,
              child: strip(PlayerLayoutSlot.topLeft, PlayerLayoutSlot.topRight, true)),
          Positioned(left: 0, right: 0, bottom: bottomGuard, child: bottom),
          if (tileLabel != null &&
              c.maxHeight >= topGuard + bottomGuard + metrics.row * 2 + MediaQuery.textScalerOf(context).scale(16) + 6)
            Positioned(
                left: edge,
                top: topGuard + metrics.row,
                right: edge,
                child: IgnorePointer(
                    child: Align(
                        alignment: Alignment.centerLeft,
                        child: DecoratedBox(
                            decoration:
                                BoxDecoration(color: AppPalette.black54, borderRadius: BorderRadius.circular(6)),
                            child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                child: Text(tileLabel!,
                                    style: const TextStyle(color: AppPalette.white, fontSize: 12),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis)))))),
        ]);
      });
}

PlayerActionLayout _withoutActions(PlayerActionLayout layout, Set<PlayerActionId> hidden) {
  bool visible(PlayerAction action) => !hidden.contains(action.id);
  return PlayerActionLayout(
    topLeft: layout.topLeft.where(visible).toList(),
    topBar: layout.topBar.where(visible).toList(),
    bar: layout.bar.where(visible).toList(),
    all: layout.all.where(visible).toList(),
    overflow: layout.overflow.where(visible).toList(),
    showMore: layout.showMore,
  );
}
