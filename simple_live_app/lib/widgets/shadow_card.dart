import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';

/// Prism 色调表面卡片（超椭圆连续圆角，支持点击、长按与桌面右键）。
class ShadowCard extends StatelessWidget {
  final Widget child;
  final double radius;
  final Color? color;
  final Function()? onTap;
  final Function()? onLongPress;

  const ShadowCard({
    required this.child,
    this.radius = AppCorner.md,
    this.color,
    this.onTap,
    this.onLongPress,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final fill = color ?? SurfaceLevel.card.colorOf(scheme);
    final shape = AppShape.all(radius);
    final content = PressSurface(
      fill: fill,
      shape: shape,
      onPressed: onTap == null ? null : () => onTap!(),
      inert: onTap == null && onLongPress == null,
      clipsChild: true,
      child: child,
    );
    if (onLongPress == null) {
      return content;
    }
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onLongPress: () {
        AppHaptics.medium();
        onLongPress!();
      },
      onSecondaryTap: () => onLongPress!(),
      child: content,
    );
  }
}
