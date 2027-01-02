import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';

/// 设置页通用开关（基于 `prism_ui` 原生 `ListRow` + `Switch`）。
///
/// - 开液态玻璃时按压开关滑块会升起为透明 `LensGlass` 透镜；
/// - 关液态玻璃时保留同等弹性拉伸动效，呈现纯色莫奈风格。
class SettingsSwitch extends StatelessWidget {
  final bool value;
  final String title;
  final String? subtitle;
  final TextStyle? titleStyle;
  final Function(bool) onChanged;
  final bool locked;
  final String? lockedHint;

  const SettingsSwitch({
    required this.value,
    required this.title,
    this.subtitle,
    this.titleStyle,
    required this.onChanged,
    this.locked = false,
    this.lockedHint,
    super.key,
  });

  void _onLockedTap() {
    final hint = lockedHint;
    if (hint == null || hint.isEmpty) {
      assert(false, 'SettingsSwitch: locked 时必须提供 lockedHint，否则点击没有任何反馈');
      return;
    }
    AppHaptics.warning();
    AppOverlay.showToast(hint, level: BannerLevel.warning);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final row = PressSurface(
      fill: AppPalette.transparent,
      shape: AppShape.none,
      onPressed: locked
          ? _onLockedTap
          : () {
              AppHaptics.selection();
              onChanged(!value);
            },
      child: ListRow(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        title: Text(
          title,
          style: titleStyle ??
              AppTextStyle.subheadline.of(context).copyWith(
                    color: scheme.onSurface,
                  ),
        ),
        subtitle: subtitle != null
            ? Text(
                subtitle!,
                style: AppTextStyle.caption1.of(context).copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              )
            : null,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (locked) ...[
              Icon(
                AppIcons.lock,
                size: 16,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
              ),
              const SizedBox(width: 6),
            ],
            IgnorePointer(
              ignoring: locked,
              child: Opacity(
                opacity: locked ? 0.5 : 1.0,
                child: Switch(
                  value: value,
                  onChanged: locked
                      ? null
                      : (next) {
                          AppHaptics.selection();
                          onChanged(next);
                        },
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (locked && lockedHint != null && lockedHint!.isNotEmpty) {
      return Tooltip(
        message: lockedHint!,
        child: row,
      );
    }
    return row;
  }
}
