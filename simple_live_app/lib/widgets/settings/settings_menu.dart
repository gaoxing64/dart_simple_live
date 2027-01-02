import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_dialogs.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';

class SettingsMenu<T> extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Map<T, String> valueMap;
  final T value;
  final Widget? trailing;
  final Function(T)? onChanged;

  const SettingsMenu({
    required this.title,
    required this.value,
    required this.valueMap,
    this.subtitle,
    this.onChanged,
    this.trailing,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxTrailingWidth =
            constraints.hasBoundedWidth && constraints.maxWidth.isFinite ? constraints.maxWidth * 0.55 : null;
        return PressSurface(
          fill: AppPalette.transparent,
          shape: AppShape.none,
          onPressed: () => openMenu(context),
          child: ListRow(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            title: Text(
              title,
              style: AppTextStyle.subheadline.of(context).copyWith(
                    color: scheme.onSurface,
                  ),
            ),
            subtitle: subtitle == null
                ? null
                : Text(
                    subtitle!,
                    style: AppTextStyle.caption1.of(context).copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
            trailing: trailing ??
                ConstrainedBox(
                  constraints:
                      maxTrailingWidth == null ? const BoxConstraints() : BoxConstraints(maxWidth: maxTrailingWidth),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          (valueMap[value] ?? '').tr,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.footnote.of(context).copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                      AppStyle.hGap4,
                      GlyphIcon(
                        Glyphs.chevronForward,
                        size: 16,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
          ),
        );
      },
    );
  }

  void openMenu(BuildContext context) {
    FocusManager.instance.primaryFocus?.unfocus();
    final keys = valueMap.keys.toList();
    AppDialogs.showAdaptiveSheet<void>(
      context: context,
      title: title,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        children: [
          for (var i = 0; i < keys.length; i++) ...[
            if (i > 0) const SizedBox(height: 4),
            _MenuOptionRow(
              label: (valueMap[keys[i]]?.tr) ?? '-',
              selected: keys[i] == value,
              onTap: () {
                AppHaptics.selection();
                Navigator.of(context).pop();
                onChanged?.call(keys[i]);
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _MenuOptionRow extends StatelessWidget {
  const _MenuOptionRow({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Card(
        fill: selected ? scheme.primary.withValues(alpha: 0.12) : AppPalette.transparent,
        radius: AppCorner.md,
        onPressed: onTap,
        child: ListRow(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          title: Text(
            label,
            style: AppTextStyle.subheadline.of(context, emphasized: selected).copyWith(
                  color: selected ? scheme.primary : scheme.onSurface,
                ),
          ),
          trailing: selected ? GlyphIcon(Glyphs.check, size: 18, color: scheme.primary) : null,
        ),
      ),
    );
  }
}
