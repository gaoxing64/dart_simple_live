import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/widgets/shadow_card.dart';

/// 骨架屏呼吸动画：0.07 ~ 0.16 的不透明度
const Duration _kPulseDuration = Duration(milliseconds: 900);
const double _kPulseMin = 0.07;
const double _kPulseMax = 0.16;

Color _skeletonBaseColor(BuildContext context) {
  return Theme.of(context).colorScheme.onSurface;
}

/// 骨架块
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
    this.radius = M3EShape.small,
    this.borderRadius,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: borderRadius ?? BorderRadius.circular(radius),
      ),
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

/// 直播间卡片骨架，形状与 [LiveRoomCard] 像素级一致（16dp 圆角 + 110 高封面）。
class LiveRoomCardSkeleton extends StatelessWidget {
  const LiveRoomCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final color = _skeletonBaseColor(context);
    return ShadowCard(
      radius: M3EShape.large,
      child: _SkeletonPulse(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkeletonBox(
              height: 110,
              color: color,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(M3EShape.large),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(height: 14, color: color, radius: M3EShape.small),
                  const SizedBox(height: 7),
                  SkeletonBox(height: 12, width: 96, color: color, radius: M3EShape.small),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 列表行骨架（圆形头像 + 两行文字）。
class ListRowSkeleton extends StatelessWidget {
  const ListRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final color = _skeletonBaseColor(context);
    return ShadowCard(
      radius: M3EShape.large,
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
                    SkeletonBox(height: 14, color: color, radius: M3EShape.small),
                    const SizedBox(height: 8),
                    SkeletonBox(height: 12, width: 120, color: color, radius: M3EShape.small),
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
