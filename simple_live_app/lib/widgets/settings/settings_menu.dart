import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';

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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxTrailingWidth =
            constraints.hasBoundedWidth && constraints.maxWidth.isFinite ? constraints.maxWidth * 0.55 : null;
        return ListTile(
          visualDensity: VisualDensity.compact,
          title: Text(
            title,
            style: theme.textTheme.bodyLarge,
          ),
          contentPadding: AppStyle.edgeInsetsL16.copyWith(right: 10),
          subtitle: subtitle == null
              ? null
              : Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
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
                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                    AppStyle.hGap4,
                    Icon(
                      Icons.chevron_right_rounded,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
          onTap: () => openMenu(context),
        );
      },
    );
  }

  void openMenu(BuildContext context) {
    FocusManager.instance.primaryFocus?.unfocus();
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheetContext) {
        final sheetScheme = Theme.of(sheetContext).colorScheme;
        final keys = valueMap.keys.toList();
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.72,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Text(
                  title,
                  style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final key in keys)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Semantics(
                            selected: key == value,
                            inMutuallyExclusiveGroup: true,
                            child: Material(
                              color: key == value ? sheetScheme.secondaryContainer : Colors.transparent,
                              borderRadius: M3EShape.radiusLarge,
                              clipBehavior: Clip.antiAlias,
                              child: ListTile(
                                shape: const RoundedRectangleBorder(borderRadius: M3EShape.radiusLarge),
                                title: Text(
                                  (valueMap[key]?.tr) ?? "-",
                                  style: Theme.of(sheetContext).textTheme.bodyLarge?.copyWith(
                                        fontWeight: key == value ? FontWeight.w600 : FontWeight.w400,
                                        color: key == value ? sheetScheme.onSecondaryContainer : sheetScheme.onSurface,
                                      ),
                                ),
                                trailing: key == value
                                    ? Icon(Icons.check_rounded, color: sheetScheme.onSecondaryContainer)
                                    : null,
                                onTap: () {
                                  M3EHaptics.selection();
                                  Get.back();
                                  onChanged?.call(key);
                                },
                              ),
                            ),
                          ),
                        ),
                      const BottomPadding(minimum: 16),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
