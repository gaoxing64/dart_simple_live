import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';

/// Prism 胶囊筛选芯片。
class FilterButton extends StatelessWidget {
  final bool selected;
  final String text;
  final Function()? onTap;

  const FilterButton({
    this.selected = false,
    required this.text,
    this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return PressSurface(
      fill: selected ? scheme.secondaryContainer : SurfaceLevel.card.colorOf(scheme),
      shape: AppShape.full,
      side: selected ? BorderSide.none : BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      onPressed: onTap == null
          ? null
          : () {
              AppHaptics.selection();
              onTap!.call();
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              GlyphIcon(
                Glyphs.check,
                size: 14,
                color: scheme.onSecondaryContainer,
              ),
              AppStyle.hGap4,
            ],
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.footnote.of(context, emphasized: selected).copyWith(
                      color: selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
