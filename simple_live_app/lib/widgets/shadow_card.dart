import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';

/// Material 3 Expressive 色调表面卡片。
///
/// 使用 M3 表面层级（浅色 `surfaceContainerLow` + 极淡 `outlineVariant` 描边，
/// 深色 `surfaceContainerHigh`）替代旧的灰色外部投影，默认采用 M3E `large` 16dp 圆角。
class ShadowCard extends StatelessWidget {
  final Widget child;
  final double radius;
  final Color? color;
  final Function()? onTap;
  final Function()? onLongPress;

  const ShadowCard({
    required this.child,
    this.radius = M3EShape.large,
    this.color,
    this.onTap,
    this.onLongPress,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final borderRadius = BorderRadius.circular(radius);

    return Material(
      color: color ?? (isDark ? scheme.surfaceContainerHigh : scheme.surfaceContainerLow),
      shape: RoundedRectangleBorder(
        borderRadius: borderRadius,
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: isDark ? 0.25 : 0.45),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: borderRadius,
        onLongPress: onLongPress,
        // 桌面端右键 = 移动端长按，复用同一个回调。
        onSecondaryTap: onLongPress,
        onTap: onTap,
        child: child,
      ),
    );
  }
}
