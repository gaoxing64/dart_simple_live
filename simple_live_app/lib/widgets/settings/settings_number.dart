import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/spring_bottom_sheet.dart';

class SettingsNumber extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String unit;
  final int value;
  final int step;
  final int min;
  final int max;
  final String? displayValue;
  final Function(int)? onChanged;

  const SettingsNumber({
    required this.title,
    required this.value,
    required this.max,
    this.subtitle,
    this.onChanged,
    this.step = 1,
    this.min = 0,
    this.unit = '',
    this.displayValue,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListTile(
      visualDensity: VisualDensity.compact,
      title: Text(
        title,
        style: theme.textTheme.bodyLarge,
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
      contentPadding: AppStyle.edgeInsetsL16.copyWith(right: 12),
      trailing: Container(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: M3EShape.radiusFull,
        ),
        height: 36,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: "减少",
              padding: AppStyle.edgeInsetsA4,
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              onPressed: value <= min
                  ? null
                  : () {
                      M3EHaptics.selection();
                      final newValue = (value - step).clamp(min, max);
                      onChanged?.call(newValue);
                    },
              icon: Icon(
                Icons.remove_rounded,
                size: 18,
                color: value <= min ? scheme.onSurfaceVariant.withValues(alpha: 0.38) : scheme.onSurface,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                displayValue ?? "$value$unit",
                maxLines: 1,
                softWrap: false,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                  fontFeatures: kTabularFigures,
                ),
              ),
            ),
            IconButton(
              tooltip: "增加",
              padding: AppStyle.edgeInsetsA4,
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              onPressed: value >= max
                  ? null
                  : () {
                      M3EHaptics.selection();
                      final newValue = (value + step).clamp(min, max);
                      onChanged?.call(newValue);
                    },
              icon: Icon(
                Icons.add_rounded,
                size: 18,
                color: value >= max ? scheme.onSurfaceVariant.withValues(alpha: 0.38) : scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
      onTap: () => openSilder(context),
    );
  }

  void openSilder(BuildContext context) {
    FocusManager.instance.primaryFocus?.unfocus();
    final newValue = value.obs;
    showSpringBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final scheme = theme.colorScheme;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  Obx(
                    () => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer,
                        borderRadius: M3EShape.radiusFull,
                      ),
                      child: Text(
                        "${newValue.value.humanizedCount(locale: 'zh_CN')}$unit",
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: scheme.onSecondaryContainer,
                          fontFeatures: kTabularFigures,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              AppStyle.vGap12,
              Obx(
                () => Slider(
                  value: newValue.value.toDouble().clamp(min.toDouble(), max.toDouble()),
                  min: min.toDouble(),
                  max: max.toDouble(),
                  onChanged: (e) {
                    newValue.value = e.round();
                  },
                ),
              ),
              AppStyle.vGap12,
              FilledButton(
                onPressed: () {
                  M3EHaptics.light();
                  onChanged?.call(newValue.value);
                  Get.back();
                },
                child: const Text("确定"),
              ),
              const BottomPadding(minimum: 16),
            ],
          ),
        );
      },
    );
  }
}
