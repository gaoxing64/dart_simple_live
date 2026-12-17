import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';

import 'live_time_shift.dart';
import 'player_actions.dart';

String _clock(double seconds) {
  final total = seconds.round().clamp(0, 3600);
  final minutes = (total ~/ 60).toString().padLeft(2, '0');
  return '$minutes:${(total % 60).toString().padLeft(2, '0')}';
}

class LiveTimeShiftBar extends StatelessWidget {
  const LiveTimeShiftBar(
      {super.key, required this.controller, required this.host, required this.child, this.padding = EdgeInsets.zero});

  final LiveTimeShiftController controller;
  final PlayerHost host;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    if (host != PlayerHost.windowed && host != PlayerHost.fullscreen) return _bottomBar(null);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final range = controller.window;
        if (range == null && !controller.behind) return _bottomBar(null);
        return _bottomBar(SizedBox(
          height: 48,
          child: LayoutBuilder(builder: (context, constraints) {
            final width = constraints.maxWidth;
            final compact = width < 400;
            final iconOnly = width < 248;
            final showTime = width >= 168;
            final timeWidth = !showTime
                ? 0.0
                : compact
                    ? 48.0
                    : 100.0;
            final actionWidth = iconOnly
                ? 48.0
                : compact
                    ? 76.0
                    : 104.0;
            final action = _LiveAction(controller: controller, compact: compact, iconOnly: iconOnly);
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
                      ),
                    ),
                    SizedBox(width: actionWidth, child: Align(alignment: Alignment.centerRight, child: action)),
                  ],
                ),
                if (controller.dragging)
                  Positioned(
                    left: bubbleLeft,
                    bottom: 46,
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
              ? const [Colors.transparent, Colors.black87]
              : const [Colors.transparent, Color(0xA0060E21), Colors.black87],
          stops: timeline == null ? null : const [0, 0.24, 1],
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
  const _TimeReadout({required this.compact, required this.behind, required this.time});

  final bool compact;
  final bool behind;
  final String time;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: DefaultTextStyle(
        style: text.labelMedium!
            .copyWith(color: Colors.white, shadows: const [Shadow(blurRadius: 5, color: Colors.black)]),
        child: Flex(
          direction: compact ? Axis.vertical : Axis.horizontal,
          crossAxisAlignment: compact ? CrossAxisAlignment.start : CrossAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(behind ? '落后' : '可回看', style: TextStyle(fontSize: compact ? 11 : 13, height: 1.3)),
            if (!compact) const SizedBox(width: 8),
            Text(time,
                style: TextStyle(
                  fontSize: text.labelLarge?.fontSize,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  fontFeatures: kTabularFigures,
                )),
          ],
        ),
      ),
    );
  }
}

class _SeekSlider extends StatefulWidget {
  const _SeekSlider({required this.range, required this.value, required this.controller, required this.dragging});

  final SeekRange range;
  final double value;
  final LiveTimeShiftController controller;
  final bool dragging;

  @override
  State<_SeekSlider> createState() => _SeekSliderState();
}

class _SeekSliderState extends State<_SeekSlider> with SingleTickerProviderStateMixin {
  late final _press = AnimationController.unbounded(vsync: this, value: widget.dragging ? 1 : 0);

  @override
  void didUpdateWidget(_SeekSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) _releaseDrag(oldWidget.controller);
    if (oldWidget.dragging == widget.dragging) return;
    final target = widget.dragging ? 1.0 : 0.0;
    if (MediaQuery.disableAnimationsOf(context)) {
      _press.value = target;
    } else {
      _press
          .animateWith(SpringSimulation(M3EMotion.spatialFast, _press.value, target, _press.velocity, snapToEnd: true));
    }
  }

  void _releaseDrag(LiveTimeShiftController controller) {
    if (!controller.dragging) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.cancelDrag());
  }

  @override
  void dispose() {
    _releaseDrag(widget.controller);
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final controller = widget.controller;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Listener(
        onPointerCancel: (_) => controller.cancelDrag(),
        child: AnimatedBuilder(
          animation: _press,
          builder: (context, child) => SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackShape: const GappedSliderTrackShape(),
              trackHeight: 6 + 2 * _press.value,
              trackGap: 6,
              thumbShape: const HandleThumbShape(),
              thumbSize: WidgetStatePropertyAll(Size(4, 24 + 5 * _press.value)),
              activeTrackColor: colors.tertiaryFixedDim,
              inactiveTrackColor: colors.tertiaryFixed.withValues(alpha: 0.42),
              thumbColor: colors.tertiaryFixed,
              overlayColor: colors.tertiaryFixed.withValues(alpha: 0.12),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            ),
            child: child!,
          ),
          child: Slider(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            min: widget.range.start,
            max: widget.range.end,
            value: widget.value,
            semanticFormatterCallback: (value) => '距直播 ${(widget.range.end - value).round()} 秒',
            onChangeStart: (value) {
              controller.beginDrag(value);
              if (controller.dragging) M3EHaptics.selection();
            },
            onChanged: controller.preview,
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
    final colors = Theme.of(context).colorScheme;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          bottom: -4,
          left: tip - 5,
          child: Transform.rotate(
            angle: math.pi / 4,
            child: ColoredBox(color: colors.tertiaryFixed, child: const SizedBox.square(dimension: 10)),
          ),
        ),
        Container(
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: colors.tertiaryFixed, borderRadius: M3EShape.radiusFull),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(time,
                textDirection: TextDirection.ltr,
                style: Theme.of(context).textTheme.labelLarge!.copyWith(
                      color: colors.onTertiaryFixed,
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
  const _LiveAction({required this.controller, required this.compact, required this.iconOnly});

  final LiveTimeShiftController controller;
  final bool compact;
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = Theme.of(context).textTheme.labelLarge!.copyWith(fontSize: 13, fontWeight: FontWeight.w600);
    if (!controller.behind) {
      return Semantics(
        label: '直播',
        excludeSemantics: true,
        child: Container(
          height: compact ? 28 : 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: const BoxDecoration(color: Color(0xD9161C2B), borderRadius: M3EShape.radiusFull),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.circle, size: 8, color: Color(0xFFFF797F)),
              if (!iconOnly) ...[
                const SizedBox(width: 5),
                Text('直播', style: label.copyWith(color: Colors.white)),
              ],
            ]),
          ),
        ),
      );
    }
    return Tooltip(
      message: '回到直播',
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: colors.tertiaryFixed,
          foregroundColor: colors.onTertiaryFixed,
          minimumSize: Size(iconOnly ? 40 : 0, compact ? 32 : 36),
          padding: EdgeInsets.symmetric(horizontal: iconOnly ? 8 : 10),
          tapTargetSize: MaterialTapTargetSize.padded,
          shape: const StadiumBorder(),
          textStyle: label,
        ),
        onPressed: controller.dragging
            ? null
            : () {
                M3EHaptics.light();
                controller.goLive();
              },
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (!compact || iconOnly) const Icon(Icons.fast_forward_rounded, size: 20),
            if (!compact) const SizedBox(width: 4),
            if (!iconOnly) const Text('回到直播'),
          ]),
        ),
      ),
    );
  }
}
