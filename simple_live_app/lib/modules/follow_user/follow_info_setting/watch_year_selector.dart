import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_dialogs.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';

/// 观看历史年份选择（基于 `prism_ui` 样式与 `AppDialogs.showMapOption`）。
class WatchYearSelector extends StatelessWidget {
  final List<int> years;
  final int value;
  final ValueChanged<int> onChanged;

  const WatchYearSelector({
    super.key,
    required this.years,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return PressSurface(
      key: const ValueKey('watch-year-menu'),
      fill: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
      shape: AppShape.full,
      onPressed: () async {
        AppHaptics.selection();
        final picked = await AppDialogs.showMapOption<int>(
          {for (final year in years) year: '$year 年'},
          value,
          context: context,
          title: '选择年份',
        );
        if (picked != null && picked != value) {
          onChanged(picked);
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$value 年',
              style: AppTextStyle.footnote.of(context, emphasized: true).copyWith(
                    color: scheme.onSurface,
                    fontFeatures: kTabularFigures,
                  ),
            ),
            AppStyle.hGap4,
            GlyphIcon(
              Glyphs.chevronDown,
              size: 14,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
