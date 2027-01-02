import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';

import 'live_time_shift.dart';
import 'player_actions.dart';
import 'player_glyphs.dart';

/// 播放器专用的纤细进度/音量滑条（取代 `prism_ui` 默认 16px 粗轨道与 44px 竖棒游标）。
class PlayerSlimSliderShape extends SliderShape {
  const PlayerSlimSliderShape({
    required this.activeColor,
    required this.inactiveColor,
    required this.thumbColor,
    this.height = 32.0,
    this.restTrackHeight = 4.0,
    this.activeTrackHeight = 6.0,
    this.restThumbRadius = 5.0,
    this.activeThumbRadius = 7.0,
  });

  final Color activeColor;
  final Color inactiveColor;
  final Color thumbColor;
  @override
  final double height;
  final double restTrackHeight;
  final double activeTrackHeight;
  final double restThumbRadius;
  final double activeThumbRadius;

  @override
  double get thumbInset => activeThumbRadius;

  @override
  void paint(
    Canvas canvas,
    Size size, {
    required double value,
    required double activation,
    required bool enabled,
    required int? divisions,
    required TextDirection textDirection,
  }) {
    final ltr = textDirection == TextDirection.ltr;
    final t = activation.clamp(0.0, 1.0);
    final trackHeight = restTrackHeight + (activeTrackHeight - restTrackHeight) * t;
    final thumbRadius = restThumbRadius + (activeThumbRadius - restThumbRadius) * t;
    final centerY = size.height / 2;
    final travel = math.max(0.0, size.width - thumbInset * 2);
    final x = thumbInset + travel * (ltr ? value : 1 - value);

    final trackRect = Rect.fromLTRB(
      thumbInset,
      centerY - trackHeight / 2,
      size.width - thumbInset,
      centerY + trackHeight / 2,
    );
    final radius = Radius.circular(trackHeight / 2);

    canvas.drawRRect(
      RRect.fromRectAndRadius(trackRect, radius),
      Paint()..color = enabled ? inactiveColor : inactiveColor.withValues(alpha: inactiveColor.a * 0.45),
    );

    final activeRect = ltr
        ? Rect.fromLTRB(trackRect.left, trackRect.top, x, trackRect.bottom)
        : Rect.fromLTRB(x, trackRect.top, trackRect.right, trackRect.bottom);
    if (activeRect.width > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(activeRect, radius),
        Paint()..color = enabled ? activeColor : activeColor.withValues(alpha: 0.45),
      );
    }

    final thumbCenter = Offset(x, centerY);
    canvas.drawCircle(
      thumbCenter + const Offset(0, 1),
      thumbRadius + 0.5,
      Paint()
        ..color = const Color(0x40000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );
    canvas.drawCircle(
      thumbCenter,
      thumbRadius,
      Paint()..color = enabled ? thumbColor : thumbColor.withValues(alpha: 0.55),
    );
  }
}

String _clock(double seconds) {
  final total = seconds.round().clamp(0, 3600);
  final minutes = (total ~/ 60).toString().padLeft(2, '0');
  return '$minutes:${(total % 60).toString().padLeft(2, '0')}';
}

class LiveTimeShiftBar extends StatelessWidget {
  const LiveTimeShiftBar(
      {super.key,
      required this.controller,
      required this.host,
      required this.child,
      this.padding = EdgeInsets.zero,
      this.dense = false});

  final LiveTimeShiftController controller;
  final PlayerHost host;
  final Widget child;
  final EdgeInsets padding;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    if (host != PlayerHost.windowed && host != PlayerHost.fullscreen) return _bottomBar(null);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final range = controller.window;
        if (range == null && !controller.behind) return _bottomBar(null);
        final timelineHeight = dense ? 24.0 : 36.0;
        return _bottomBar(SizedBox(
          height: timelineHeight,
          child: LayoutBuilder(builder: (context, constraints) {
            final width = constraints.maxWidth;
            final compact = width < 400;
            final iconOnly = width < 248;
            final showTime = width >= 168;
            final timeWidth = !showTime
                ? 0.0
                : compact
                    ? 48.0
                    : 56.0;
            final actionWidth = iconOnly
                ? 48.0
                : compact
                    ? 76.0
                    : 104.0;
            final action = _LiveAction(controller: controller, compact: compact, iconOnly: iconOnly, dense: dense);
            if (range == null || width < 104) {
              return Align(alignment: Alignment.centerRight, child: action);
            }

            final duration = range.end - range.start;
            final current = controller.behind ? controller.position.clamp(range.start, range.end) : range.end;
            final value = controller.dragging ? controller.displayPosition.clamp(range.start, range.end) : current;
            final fraction = (value - range.start) / duration;
            final trackWidth = width - timeWidth - actionWidth - 24;
            final handle = timeWidth + 12 + (trackWidth * fraction).clamp(4.0, trackWidth - 4);
            const bubbleWidth = 78.0;
            final bubbleLeft = (handle - bubbleWidth / 2).clamp(0.0, width - bubbleWidth);

            return Stack(
              clipBehavior: Clip.none,
              children: [
                Row(
                  textDirection: TextDirection.ltr,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: timeWidth,
                      child: showTime
                          ? _TimeReadout(
                              compact: compact,
                              dense: dense,
                              behind: controller.behind,
                              time: _clock(controller.behind ? range.end - current : duration),
                            )
                          : null,
                    ),
                    Expanded(
                      child: _SeekSlider(
                        range: range,
                        value: value,
                        controller: controller,
                        dragging: controller.dragging,
                        dense: dense,
                      ),
                    ),
                    SizedBox(width: actionWidth, child: Align(alignment: Alignment.centerRight, child: action)),
                  ],
                ),
                if (controller.dragging)
                  Positioned(
                    left: bubbleLeft,
                    bottom: timelineHeight - 2,
                    width: bubbleWidth,
                    child: IgnorePointer(
                      child: _PreviewBubble(time: '−${_clock(range.end - value)}', tip: handle - bubbleLeft),
                    ),
                  ),
              ],
            );
          }),
        ));
      },
    );
  }

  Widget _bottomBar(Widget? timeline) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: timeline == null
              ? const [AppPalette.transparent, AppPalette.black87]
              : dense
                  ? const [AppPalette.transparent, Color(0x88060E21), Color(0xD9060E21)]
                  : const [AppPalette.transparent, Color(0xA0060E21), AppPalette.black87],
          stops: timeline == null ? null : (dense ? const [0, 0.42, 1] : const [0, 0.24, 1]),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [if (timeline != null) timeline, child],
      ),
    );
  }
}

class _TimeReadout extends StatelessWidget {
  const _TimeReadout({required this.compact, required this.behind, required this.time, this.dense = false});

  final bool compact;
  final bool behind;
  final String time;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final fontSize = dense ? (compact ? 11.0 : 12.0) : 13.0;
    final formatted = '−$time';
    return Semantics(
      label: behind ? '落后直播 $time' : '可回看时长 $time',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          formatted,
          style: TextStyle(
            color: behind ? scheme.primary : AppPalette.white,
            fontSize: fontSize,
            height: 1.2,
            fontWeight: FontWeight.w600,
            fontFeatures: kTabularFigures,
            shadows: const [Shadow(blurRadius: 5, color: AppPalette.black)],
          ),
        ),
      ),
    );
  }
}

class _SeekSlider extends StatefulWidget {
  const _SeekSlider({
    required this.range,
    required this.value,
    required this.controller,
    required this.dragging,
    this.dense = false,
  });

  final SeekRange range;
  final double value;
  final LiveTimeShiftController controller;
  final bool dragging;
  final bool dense;

  @override
  State<_SeekSlider> createState() => _SeekSliderState();
}

class _SeekSliderState extends State<_SeekSlider> {
  @override
  void didUpdateWidget(_SeekSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) _releaseDrag(oldWidget.controller);
  }

  void _releaseDrag(LiveTimeShiftController controller) {
    if (!controller.dragging) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.cancelDrag());
  }

  @override
  void dispose() {
    _releaseDrag(widget.controller);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final scheme = context.colorScheme;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Listener(
        onPointerCancel: (_) => controller.cancelDrag(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Slider(
            min: widget.range.start,
            max: widget.range.end,
            value: widget.value,
            shape: PlayerSlimSliderShape(
              activeColor: scheme.primary,
              inactiveColor: AppPalette.white30,
              thumbColor: AppPalette.white,
              height: widget.dense ? 24.0 : 32.0,
            ),
            onChanged: (value) {
              if (!controller.dragging) {
                controller.beginDrag(value);
                if (controller.dragging) AppHaptics.selection();
              }
              controller.preview(value);
            },
            onChangeEnd: controller.endDrag,
          ),
        ),
      ),
    );
  }
}

class _PreviewBubble extends StatelessWidget {
  const _PreviewBubble({required this.time, required this.tip});

  final String time;
  final double tip;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          bottom: -4,
          left: tip - 5,
          child: Transform.rotate(
            angle: math.pi / 4,
            child: ColoredBox(color: colors.primaryContainer, child: const SizedBox.square(dimension: 10)),
          ),
        ),
        Container(
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(AppCorner.full),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(time,
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  color: colors.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  fontFeatures: kTabularFigures,
                )),
          ),
        ),
      ],
    );
  }
}

class _LiveAction extends StatelessWidget {
  const _LiveAction({required this.controller, required this.compact, required this.iconOnly, this.dense = false});

  final LiveTimeShiftController controller;
  final bool compact;
  final bool iconOnly;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final label = TextStyle(
      fontSize: dense ? 12 : 13,
      fontWeight: FontWeight.w600,
    );
    if (!controller.behind) {
      return Semantics(
        label: '直播',
        excludeSemantics: true,
        child: Container(
          height: dense ? 24 : (compact ? 28 : 32),
          padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 10),
          decoration: BoxDecoration(
            color: const Color(0xD9161C2B),
            borderRadius: BorderRadius.circular(AppCorner.full),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  color: Color(0xFFFF797F),
                  shape: BoxShape.circle,
                ),
              ),
              if (!iconOnly) ...[
                const SizedBox(width: 5),
                Text('直播', style: label.copyWith(color: AppPalette.white)),
              ],
            ]),
          ),
        ),
      );
    }
    return Tooltip(
      message: '回到直播',
      child: PressSurface(
        fill: colors.primaryContainer,
        shape: AppShape.full,
        onPressed: controller.dragging
            ? null
            : () {
                AppHaptics.light();
                controller.goLive();
              },
        child: SizedBox(
          height: dense ? 24 : (compact ? 28 : 30),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: iconOnly ? 8 : (dense ? 8 : 10)),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (!compact || iconOnly)
                  GlyphIcon(PlayerGlyphs.fastForward, size: 16, color: colors.onPrimaryContainer),
                if (!compact) const SizedBox(width: 4),
                if (!iconOnly) Text('回到直播', style: label.copyWith(color: colors.onPrimaryContainer)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
