import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';

/// 观看历史年份下拉选择（基于 `prism_ui` 原生 `PopupAnchor` + `PopupMenu`）。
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
    return PopupAnchor(
      bare: true,
      placement: PopupPlacement.overAnchorEnd,
      targetBuilder: (open) => PressSurface(
        key: const ValueKey('watch-year-menu'),
        fill: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        shape: AppShape.full,
        onPressed: () {
          AppHaptics.selection();
          open();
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
                Glyphs.picker,
                size: 14,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
      popupBuilder: (_) => PopupMenu(
        items: [
          for (final year in years)
            PopupMenuItem(
              label: '$year 年',
              checked: year == value,
              onPressed: () {
                if (year != value) {
                  AppHaptics.selection();
                  onChanged(year);
                }
              },
            ),
        ],
      ),
    );
  }
}
