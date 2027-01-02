import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/widgets/shadow_card.dart';

const Duration _kPulseDuration = Duration(milliseconds: 900);
const double _kPulseMin = 0.07;
const double _kPulseMax = 0.16;

Color _skeletonBaseColor(BuildContext context) {
  return context.colorScheme.onSurface;
}

class SkeletonBox extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;
  final BorderRadiusGeometry? borderRadius;
  final Color color;
  const SkeletonBox({
    required this.height,
    required this.color,
    this.width,
    this.radius = AppCorner.sm,
    this.borderRadius,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: borderRadius ?? BorderRadius.circular(radius),
      ),
      child: SizedBox(width: width, height: height),
    );
  }
}

class _SkeletonPulse extends StatefulWidget {
  final Widget child;
  const _SkeletonPulse({required this.child});

  @override
  State<_SkeletonPulse> createState() => _SkeletonPulseState();
}

class _SkeletonPulseState extends State<_SkeletonPulse> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  bool _animationsDisabled = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _kPulseDuration,
    );
    _opacity = Tween<double>(
      begin: _kPulseMin,
      end: _kPulseMax,
    ).animate(_controller);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disabled = MediaQuery.disableAnimationsOf(context);
    if (disabled == _animationsDisabled && (_controller.isAnimating || disabled)) {
      return;
    }
    _animationsDisabled = disabled;
    if (disabled) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_animationsDisabled) {
      return Opacity(opacity: 0.1, child: widget.child);
    }
    return AnimatedBuilder(
      animation: _opacity,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _opacity.value,
        child: child,
      ),
    );
  }
}

class LiveRoomCardSkeleton extends StatelessWidget {
  const LiveRoomCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final color = _skeletonBaseColor(context);
    return ShadowCard(
      radius: AppCorner.md,
      child: _SkeletonPulse(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkeletonBox(
              height: 110,
              width: double.infinity,
              color: color,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppCorner.md),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(
                    height: 14,
                    width: double.infinity,
                    color: color,
                    radius: AppCorner.sm,
                  ),
                  const SizedBox(height: 7),
                  SkeletonBox(
                    height: 12,
                    width: 96,
                    color: color,
                    radius: AppCorner.sm,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ListRowSkeleton extends StatelessWidget {
  const ListRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final color = _skeletonBaseColor(context);
    return ShadowCard(
      radius: AppCorner.md,
      child: _SkeletonPulse(
        child: Padding(
          padding: AppStyle.edgeInsetsA12,
          child: Row(
            children: [
              SkeletonBox(height: 48, width: 48, radius: 24, color: color),
              AppStyle.hGap12,
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(
                      height: 14,
                      width: double.infinity,
                      color: color,
                      radius: AppCorner.sm,
                    ),
                    const SizedBox(height: 8),
                    SkeletonBox(
                      height: 12,
                      width: 120,
                      color: color,
                      radius: AppCorner.sm,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
