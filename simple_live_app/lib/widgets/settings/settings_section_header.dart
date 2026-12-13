import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';

/// Material 3 Expressive 设置分组标题。
class SettingsSectionHeader extends StatelessWidget {
  const SettingsSectionHeader(
    this.title, {
    this.topPadding = 20,
    this.trailing,
    super.key,
  });

  final String title;
  final double topPadding;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textStyle = Theme.of(context).textTheme.titleSmall?.copyWith(
          color: scheme.primary,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.1,
        );
    return Padding(
      padding: EdgeInsets.fromLTRB(4, topPadding, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: textStyle),
          ),
          if (trailing != null) ...[
            AppStyle.hGap8,
            trailing!,
          ],
        ],
      ),
    );
  }
}
