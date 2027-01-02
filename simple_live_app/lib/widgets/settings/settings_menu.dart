import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_dialogs.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';

class SettingsMenu<T> extends StatefulWidget {
  /// 选项数量不超过该阈值且无自定义 `trailing` 时，默认使用原生 `PopupMenu` 下拉菜单，
  /// 避免为了 2~10 个选项弹出整屏抽屉。
  static const int kDropdownMaxItems = 10;

  final String title;
  final String? subtitle;
  final Map<T, String> valueMap;
  final T value;
  final Widget? trailing;
  final Function(T)? onChanged;

  /// 是否强制使用原地 Dropdown（`null` 时按 `trailing == null && valueMap.length <= kDropdownMaxItems` 自动判断）。
  final bool? useDropdown;

  const SettingsMenu({
    required this.title,
    required this.value,
    required this.valueMap,
    this.subtitle,
    this.onChanged,
    this.trailing,
    this.useDropdown,
    super.key,
  });

  @override
  State<SettingsMenu<T>> createState() => _SettingsMenuState<T>();
}

class _SettingsMenuState<T> extends State<SettingsMenu<T>> {
  PopupOpen? _openPopup;

  bool get _usesDropdown =>
      widget.useDropdown ?? (widget.trailing == null && widget.valueMap.length <= SettingsMenu.kDropdownMaxItems);

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final dropdown = _usesDropdown;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxTrailingWidth =
            constraints.hasBoundedWidth && constraints.maxWidth.isFinite ? constraints.maxWidth * 0.55 : null;
        final labelText = (widget.valueMap[widget.value] ?? '').tr;

        Widget buildTrailingLabel() => ConstrainedBox(
              constraints:
                  maxTrailingWidth == null ? const BoxConstraints() : BoxConstraints(maxWidth: maxTrailingWidth),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      labelText,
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
                    dropdown ? Glyphs.picker : Glyphs.chevronForward,
                    size: dropdown ? 15 : 16,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            );

        final trailingWidget = widget.trailing ??
            (dropdown
                ? PopupAnchor(
                    bare: true,
                    placement: PopupPlacement.overAnchorEnd,
                    targetBuilder: (open) {
                      _openPopup = open;
                      return buildTrailingLabel();
                    },
                    popupBuilder: (_) => PopupMenu(
                      items: [
                        for (final entry in widget.valueMap.entries)
                          PopupMenuItem(
                            label: entry.value.tr,
                            checked: entry.key == widget.value,
                            onPressed: () {
                              AppHaptics.selection();
                              widget.onChanged?.call(entry.key);
                            },
                          ),
                      ],
                    ),
                  )
                : buildTrailingLabel());

        return PressSurface(
          fill: AppPalette.transparent,
          shape: AppShape.none,
          onPressed: () {
            if (dropdown) {
              FocusManager.instance.primaryFocus?.unfocus();
              _openPopup?.call();
            } else {
              openMenu(context);
            }
          },
          child: ListRow(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            title: Text(
              widget.title,
              style: AppTextStyle.subheadline.of(context).copyWith(
                    color: scheme.onSurface,
                  ),
            ),
            subtitle: widget.subtitle == null
                ? null
                : Text(
                    widget.subtitle!,
                    style: AppTextStyle.caption1.of(context).copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
            trailing: trailingWidget,
          ),
        );
      },
    );
  }

  void openMenu(BuildContext context) {
    FocusManager.instance.primaryFocus?.unfocus();
    final keys = widget.valueMap.keys.toList();
    AppDialogs.showAdaptiveSheet<void>(
      context: context,
      title: widget.title,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        children: [
          for (var i = 0; i < keys.length; i++) ...[
            if (i > 0) const SizedBox(height: 4),
            _MenuOptionRow(
              label: (widget.valueMap[keys[i]]?.tr) ?? '-',
              selected: keys[i] == widget.value,
              onTap: () {
                AppHaptics.selection();
                Navigator.of(context).pop();
                widget.onChanged?.call(keys[i]);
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
        radius: AppCorner.xl,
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
