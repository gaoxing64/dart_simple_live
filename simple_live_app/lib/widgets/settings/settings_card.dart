import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';

/// Material 3 Expressive 设置分组容器（20dp 大圆角色调表面）。
class SettingsCard extends StatelessWidget {
  final Widget child;
  final double radius;

  const SettingsCard({
    required this.child,
    this.radius = M3EShape.largeIncreased,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: isDark ? scheme.surfaceContainer : scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: isDark ? 0.22 : 0.45),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTileTheme.merge(
        shape: const RoundedRectangleBorder(),
        child: child,
      ),
    );
  }
}
