import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';

/// Material 3 Expressive 胶囊筛选芯片。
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
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap == null
            ? null
            : () {
                M3EHaptics.selection();
                onTap!.call();
              },
        child: AnimatedContainer(
          duration: M3EMotion.durationOf(context, M3EMotion.fast),
          curve: M3EMotion.emphasizedDecelerate,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? scheme.secondaryContainer : scheme.surfaceContainerLow,
            borderRadius: M3EShape.radiusFull,
            border: Border.all(
              color: selected ? Colors.transparent : scheme.outlineVariant.withValues(alpha: 0.7),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                Icon(Icons.check_rounded, size: 15, color: scheme.onSecondaryContainer),
                AppStyle.hGap4,
              ],
              Flexible(
                child: Text(
                  text,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
