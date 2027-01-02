import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

/// Prism Inset Grouped 设置分组容器（`AppCorner.listGroup` 连续超椭圆圆角）。
class SettingsCard extends StatelessWidget {
  final Widget child;
  final double radius;

  const SettingsCard({
    required this.child,
    this.radius = AppCorner.listGroup,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final level = SurfaceLevel.card;
    return SurfaceScope(
      level: level,
      child: Surface(
        color: level.colorOf(scheme),
        shape: AppShape.all(radius),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}
