import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';

/// Prism 设置分组标题（对齐 iOS Inset Grouped 风格）。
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
    final scheme = context.colorScheme;
    final textStyle = AppTextStyle.footnote.of(context, emphasized: true).copyWith(color: scheme.onSurfaceVariant);
    return Padding(
      padding: EdgeInsets.fromLTRB(12, topPadding, 12, 8),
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
