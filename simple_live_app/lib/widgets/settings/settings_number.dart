import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_dialogs.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/ui_essentials.dart';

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
          curve: Easing.standardDecelerate,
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
    final scheme = context.colorScheme;
    return PressSurface(
      fill: AppPalette.transparent,
      shape: AppShape.none,
      onPressed: () {
        if (inline) {
          FocusManager.instance.primaryFocus?.unfocus();
          setState(() => _sliderExpanded = !_sliderExpanded);
        } else {
          openSilder(context);
        }
      },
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
        trailing: DecoratedBox(
          decoration: ShapeDecoration(
            color: scheme.surfaceContainerHighest,
            shape: AppShape.full,
          ),
          child: SizedBox(
            height: 36,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: '减少',
                  style: ButtonStyle.from(
                    minimumSize: const Size(34, 34),
                    padding: AppStyle.edgeInsetsA4,
                    tapTargetSize: TapTargetSize.shrinkWrap,
                  ),
                  onPressed: value <= min
                      ? null
                      : () {
                          AppHaptics.selection();
                          final newValue = (value - step).clamp(min, max);
                          onChanged?.call(newValue);
                        },
                  icon: Icon(
                    AppIcons.remove,
                    size: 16,
                    color: value <= min ? scheme.onSurfaceVariant.withValues(alpha: 0.38) : scheme.onSurface,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    displayValue ?? '$value$unit',
                    maxLines: 1,
                    softWrap: false,
                    textAlign: TextAlign.center,
                    style: AppTextStyle.footnote.of(context, emphasized: true).copyWith(
                          color: scheme.onSurface,
                          fontFeatures: kTabularFigures,
                        ),
                  ),
                ),
                IconButton(
                  tooltip: '增加',
                  style: ButtonStyle.from(
                    minimumSize: const Size(34, 34),
                    padding: AppStyle.edgeInsetsA4,
                    tapTargetSize: TapTargetSize.shrinkWrap,
                  ),
                  onPressed: value >= max
                      ? null
                      : () {
                          AppHaptics.selection();
                          final newValue = (value + step).clamp(min, max);
                          onChanged?.call(newValue);
                        },
                  icon: Icon(
                    AppIcons.add,
                    size: 16,
                    color: value >= max ? scheme.onSurfaceVariant.withValues(alpha: 0.38) : scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void openSilder(BuildContext context) {
    FocusManager.instance.primaryFocus?.unfocus();
    final newValue = value.obs;
    AppDialogs.showAdaptiveSheet<void>(
      context: context,
      title: title,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Obx(
                () => DecoratedBox(
                  decoration: ShapeDecoration(
                    color: context.colorScheme.secondaryContainer,
                    shape: AppShape.full,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Text(
                      "${newValue.value.humanizedCount(locale: 'zh_CN')}$unit",
                      style: AppTextStyle.subheadline.of(context, emphasized: true).copyWith(
                            color: context.colorScheme.onSecondaryContainer,
                            fontFeatures: kTabularFigures,
                          ),
                    ),
                  ),
                ),
              ),
            ),
            AppStyle.vGap16,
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
            AppStyle.vGap24,
            FilledButton(
              onPressed: () {
                AppHaptics.light();
                onChanged?.call(newValue.value);
                Navigator.of(context).pop();
              },
              child: const Text('确定'),
            ),
          ],
        ),
      ),
    );
  }
}
