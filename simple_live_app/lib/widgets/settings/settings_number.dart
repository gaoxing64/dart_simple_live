import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/spring_bottom_sheet.dart';

/// 直播间右侧面板／侧栏内的数字项改为行内展开滑块，避免再从底部弹出盖住画面。
class SettingsNumberSliderScope extends InheritedWidget {
  const SettingsNumberSliderScope({
    super.key,
    required this.inline,
    required super.child,
  });

  final bool inline;

  static bool isInlineOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsNumberSliderScope>()?.inline ?? false;

  @override
  bool updateShouldNotify(SettingsNumberSliderScope oldWidget) => inline != oldWidget.inline;
}

class SettingsNumber extends StatefulWidget {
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
  State<SettingsNumber> createState() => _SettingsNumberState();
}

class _SettingsNumberState extends State<SettingsNumber> {
  bool _sliderExpanded = false;

  String get title => widget.title;
  String? get subtitle => widget.subtitle;
  String get unit => widget.unit;
  int get value => widget.value;
  int get step => widget.step;
  int get min => widget.min;
  int get max => widget.max;
  String? get displayValue => widget.displayValue;
  Function(int)? get onChanged => widget.onChanged;

  @override
  Widget build(BuildContext context) {
    final inline = SettingsNumberSliderScope.isInlineOf(context);
    final tile = _buildTile(context, inline);
    if (!inline) return tile;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        tile,
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _sliderExpanded ? _buildInlineSlider() : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  Widget _buildInlineSlider() {
    final span = max - min;
    final stepCount = (step > 0 && span % step == 0) ? span ~/ step : null;
    final divisions = (stepCount != null && stepCount > 0 && stepCount <= 60) ? stepCount : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Slider(
        value: value.toDouble().clamp(min.toDouble(), max.toDouble()),
        min: min.toDouble(),
        max: max.toDouble(),
        divisions: divisions,
        onChanged: (raw) {
          final snapped =
              step > 1 ? (min + ((raw - min) / step).round() * step).clamp(min, max) : raw.round().clamp(min, max);
          if (snapped != value) onChanged?.call(snapped);
        },
      ),
    );
  }

  Widget _buildTile(BuildContext context, bool inline) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListTile(
      visualDensity: VisualDensity.compact,
      title: Text(title, style: theme.textTheme.bodyLarge),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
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
      onTap: () {
        if (inline) {
          FocusManager.instance.primaryFocus?.unfocus();
          setState(() => _sliderExpanded = !_sliderExpanded);
        } else {
          openSilder(context);
        }
      },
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
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Obx(
                    () => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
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
                  value: newValue.value.toDouble().clamp(
                        min.toDouble(),
                        max.toDouble(),
                      ),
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
