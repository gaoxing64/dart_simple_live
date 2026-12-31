import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';

/// 设置页通用开关（M3 Expressive 视觉 + 触觉反馈）。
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

  void _onLockedTap(BuildContext context) {
    final hint = lockedHint;
    if (hint == null || hint.isEmpty) {
      assert(false, 'SettingsSwitch: locked 时必须提供 lockedHint，否则点击没有任何反馈');
      return;
    }
    M3EHaptics.warning();
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) {
      Get.snackbar(title, hint, duration: const Duration(seconds: 2));
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(hint),
          behavior: SnackBarBehavior.floating,
          width: (MediaQuery.sizeOf(context).width - 32).clamp(0.0, 420.0),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tile = SwitchListTile(
      title: Text(
        title,
        style: titleStyle ?? theme.textTheme.bodyLarge,
      ),
      contentPadding: AppStyle.edgeInsetsL16.copyWith(right: 10),
      subtitle: subtitle != null
          ? Text(
              subtitle!,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            )
          : null,
      value: value,
      onChanged: locked
          ? (_) => _onLockedTap(context)
          : (next) {
              M3EHaptics.selection();
              onChanged(next);
            },
      thumbIcon: WidgetStateProperty.resolveWith<Icon?>((states) {
        if (locked) {
          return Icon(
            Icons.lock,
            size: 16,
            color: value ? scheme.primary : scheme.surface,
          );
        }
        if (states.contains(WidgetState.selected)) {
          return Icon(Icons.check, size: 16, color: scheme.primary);
        }
        return null;
      }),
      thumbColor: WidgetStateProperty.resolveWith<Color>((states) {
        if (locked) {
          return value ? scheme.onPrimary : scheme.outline.withValues(alpha: 0.55);
        }
        if (states.contains(WidgetState.selected)) {
          return scheme.onPrimary;
        }
        return scheme.outline;
      }),
      trackColor: WidgetStateProperty.resolveWith<Color>((states) {
        if (locked) {
          return value ? scheme.primary.withValues(alpha: 0.38) : scheme.surfaceContainerHighest.withValues(alpha: 0.6);
        }
        if (states.contains(WidgetState.selected)) {
          return scheme.primary;
        }
        return scheme.surfaceContainerHighest;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith<Color>((states) {
        if (states.contains(WidgetState.selected)) {
          return Colors.transparent;
        }
        return locked ? scheme.outline.withValues(alpha: 0.38) : scheme.outline;
      }),
    );
    if (locked && lockedHint != null && lockedHint!.isNotEmpty) {
      return Tooltip(
        message: lockedHint!,
        child: tile,
      );
    }
    return tile;
  }
}
