import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';

/// Material 3 Expressive 分段列表容器。
///
/// 与传统整卡 + 分割线不同，M3 Expressive 将同一分组内的条目渲染为独立的色调表面块，
/// 条目之间留出 2.5dp 呼吸间隙，首末项外角 20dp、相邻内角 4dp；同时通过
/// `ListTileTheme.merge` 让每行的水波纹/悬停高亮精准贴合各自的分段圆角。
class M3ESegmentedGroup extends StatelessWidget {
  const M3ESegmentedGroup({
    required this.children,
    this.gap = 2.5,
    super.key,
  });

  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final tileColor = isDark ? scheme.surfaceContainer : scheme.surfaceContainerLow;
    final borderColor = scheme.outlineVariant.withValues(alpha: isDark ? 0.18 : 0.38);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(height: gap),
          _SegmentedTileShell(
            radius: M3EShape.segmentedRadius(i, children.length),
            color: tileColor,
            borderColor: borderColor,
            child: children[i],
          ),
        ],
      ],
    );
  }
}

class _SegmentedTileShell extends StatelessWidget {
  const _SegmentedTileShell({
    required this.radius,
    required this.color,
    required this.borderColor,
    required this.child,
  });

  final BorderRadius radius;
  final Color color;
  final Color borderColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: radius,
      side: BorderSide(color: borderColor),
    );
    return Material(
      color: color,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: ListTileTheme.merge(
        shape: RoundedRectangleBorder(borderRadius: radius),
        child: child,
      ),
    );
  }
}
