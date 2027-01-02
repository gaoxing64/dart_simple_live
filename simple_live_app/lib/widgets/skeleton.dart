import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/widgets/shadow_card.dart';

/// 与 `prism_ui` 的 `SkeletonPill` / `SkeletonText` 同步的全局时钟呼吸周期（1600ms 余弦波）。
const Duration _kPrismSkeletonPeriod = Duration(milliseconds: 1600);

/// 骨架占位矩形/圆形块：复用 `prism_ui` 同源的 `surfaceContainerHighest` 填充与全局时钟同步呼吸，
/// 确保所有同时挂载或后挂载的骨架块节奏完全一致。
class SkeletonBox extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;
  final BorderRadiusGeometry? borderRadius;
  final Color? color;
  const SkeletonBox({
    required this.height,
    this.color,
    this.width,
    this.radius = AppCorner.sm,
    this.borderRadius,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final fill = color ?? context.colorScheme.surfaceContainerHighest;
    final shape = borderRadius != null
        ? RoundedRectangleBorder(borderRadius: borderRadius!)
        : RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
    final block = DecoratedBox(
      decoration: ShapeDecoration(color: fill, shape: shape),
      child: SizedBox(width: width, height: height),
    );
    return ExcludeSemantics(
      child: _PrismSkeletonPulse(child: block),
    );
  }
}

class _PrismSkeletonPulse extends StatefulWidget {
  final Widget child;
  const _PrismSkeletonPulse({required this.child});

  @override
  State<_PrismSkeletonPulse> createState() => _PrismSkeletonPulseState();
}

class _PrismSkeletonPulseState extends State<_PrismSkeletonPulse> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    // 与 prism_ui 的 SkeletonPill 对齐：用墙钟初始相位保证整页骨架同频呼吸。
    _controller = AnimationController(
      vsync: this,
      duration: _kPrismSkeletonPeriod,
      value: DateTime.now().millisecondsSinceEpoch %
          _kPrismSkeletonPeriod.inMilliseconds /
          _kPrismSkeletonPeriod.inMilliseconds,
    );
    _opacity = _controller.drive(const _CosinePulse());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.disableAnimations) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (context.disableAnimations) {
      return widget.child;
    }
    return FadeTransition(opacity: _opacity, child: widget.child);
  }
}

class _CosinePulse extends Animatable<double> {
  const _CosinePulse();

  @override
  double transform(double t) => 0.72 + 0.28 * math.cos(2 * math.pi * t);
}

class LiveRoomCardSkeleton extends StatelessWidget {
  const LiveRoomCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const ShadowCard(
      radius: AppCorner.md,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(
            height: 110,
            width: double.infinity,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(AppCorner.md),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(10, 9, 10, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonPill(width: double.infinity, height: 14),
                SizedBox(height: 7),
                SkeletonPill(width: 96, height: 12),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ListRowSkeleton extends StatelessWidget {
  const ListRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const ShadowCard(
      radius: AppCorner.md,
      child: Padding(
        padding: AppStyle.edgeInsetsA12,
        child: Row(
          children: [
            SkeletonPill(width: 48, height: 48),
            AppStyle.hGap12,
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonPill(width: double.infinity, height: 14),
                  SizedBox(height: 8),
                  SkeletonPill(width: 120, height: 12),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
