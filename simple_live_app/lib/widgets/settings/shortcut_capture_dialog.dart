/// 快捷键录制对话框：按下组合键即录入，支持「恢复默认」与「不设置」。
///
/// 全部基于 `prism_ui` 原生 `showFloatingDialog` / `AlertDialog` 实现。
library;

import 'package:flutter/services.dart' show HardwareKeyboard, KeyDownEvent, KeyEvent, KeyRepeatEvent;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/models/shortcut_binding.dart';

class ShortcutEditResult {
  const ShortcutEditResult.saved(ShortcutBinding b)
      : binding = b,
        toDefault = false,
        unset = false;

  const ShortcutEditResult.toDefault()
      : binding = null,
        toDefault = true,
        unset = false;

  const ShortcutEditResult.unset()
      : binding = null,
        toDefault = false,
        unset = true;

  const ShortcutEditResult.cancelled()
      : binding = null,
        toDefault = false,
        unset = false;

  final ShortcutBinding? binding;
  final bool toDefault;
  final bool unset;

  bool get isCancelled => binding == null && !toDefault && !unset;
}

Future<ShortcutEditResult> showShortcutCaptureDialog({
  BuildContext? context,
  required String title,
  required ShortcutBinding? current,
  required ShortcutBinding? defaultBinding,
}) async {
  final ctx = context ?? AppRouter.context;
  final result = await showFloatingDialog<ShortcutEditResult>(
    context: ctx,
    dismissible: false,
    child: _ShortcutCaptureDialog(
      title: title,
      current: current,
      defaultBinding: defaultBinding,
    ),
  );
  return result ?? const ShortcutEditResult.cancelled();
}

class _ShortcutCaptureDialog extends StatefulWidget {
  const _ShortcutCaptureDialog({
    required this.title,
    required this.current,
    required this.defaultBinding,
  });

  final String title;
  final ShortcutBinding? current;
  final ShortcutBinding? defaultBinding;

  @override
  State<_ShortcutCaptureDialog> createState() => _ShortcutCaptureDialogState();
}

class _ShortcutCaptureDialogState extends State<_ShortcutCaptureDialog> {
  ShortcutBinding? _recorded;
  bool _shift = false, _ctrl = false, _alt = false, _meta = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _recorded = widget.current;
  }

  bool get _alreadyDefault {
    final def = widget.defaultBinding;
    return def != null && _recorded != null && _recorded == def;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyRepeatEvent) {
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent) {
      _syncModifiers();
      return KeyEventResult.handled;
    }

    final key = event.logicalKey;
    if (isModifierKey(key)) {
      _syncModifiers();
      return KeyEventResult.handled;
    }

    if (isForbiddenShortcutKey(key)) {
      setState(() {
        _error = '这个键不能绑定（会破坏界面的键盘导航）';
      });
      return KeyEventResult.handled;
    }

    final hk = HardwareKeyboard.instance;
    setState(() {
      _recorded = ShortcutBinding(
        key,
        shift: hk.isShiftPressed,
        ctrl: hk.isControlPressed,
        alt: hk.isAltPressed,
        meta: hk.isMetaPressed,
      );
      _error = null;
    });
    return KeyEventResult.handled;
  }

  void _syncModifiers() {
    final hk = HardwareKeyboard.instance;
    final next = (
      hk.isShiftPressed,
      hk.isControlPressed,
      hk.isAltPressed,
      hk.isMetaPressed,
    );
    if (next.$1 == _shift && next.$2 == _ctrl && next.$3 == _alt && next.$4 == _meta) {
      return;
    }
    setState(() {
      _shift = next.$1;
      _ctrl = next.$2;
      _alt = next.$3;
      _meta = next.$4;
    });
  }

  Widget _button(Widget child) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: AlertDialog(
        title: widget.title,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: ShapeDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                shape: AppShape.md,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 72),
                child: Padding(
                  padding: AppStyle.edgeInsetsA12,
                  child: Center(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ..._chips(context),
                        if (_recorded == null && !_previewing)
                          Text(
                            '请按下组合键',
                            style: AppTextStyle.subheadline.of(context).copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (_error != null) ...[
              AppStyle.vGap8,
              Text(
                _error!,
                style: AppTextStyle.caption1.of(context).copyWith(
                      color: scheme.error,
                    ),
              ),
            ],
            AppStyle.vGap12,
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                _button(
                  TextButton.icon(
                    onPressed: _alreadyDefault
                        ? null
                        : () => Navigator.of(context).pop(
                              const ShortcutEditResult.toDefault(),
                            ),
                    icon: const Icon(AppIcons.restore, size: 16),
                    label: const Text('恢复默认', maxLines: 1, softWrap: false),
                  ),
                ),
                _button(
                  TextButton.icon(
                    onPressed: _recorded == null
                        ? null
                        : () => Navigator.of(context).pop(
                              const ShortcutEditResult.unset(),
                            ),
                    icon: const Icon(AppIcons.close, size: 16),
                    label: const Text('不设置', maxLines: 1, softWrap: false),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          _button(
            TextButton(
              onPressed: () => Navigator.of(context).pop(
                const ShortcutEditResult.cancelled(),
              ),
              child: const Text('取消'),
            ),
          ),
          _button(
            TextButton(
              onPressed: _recorded == null ? null : () => _save(context),
              child: const Text('保存'),
            ),
          ),
        ],
      ),
    );
  }

  void _save(BuildContext context) {
    final recorded = _recorded;
    if (recorded == null) return;
    Navigator.of(context).pop(ShortcutEditResult.saved(recorded));
  }

  bool get _previewing => _shift || _ctrl || _alt || _meta;

  List<Widget> _chips(BuildContext context) {
    final scheme = context.colorScheme;
    final names = <String>[];
    final recorded = _recorded;
    if (recorded != null) {
      if (recorded.shift) names.add('Shift');
      if (recorded.ctrl) names.add('Ctrl');
      if (recorded.alt) names.add('Alt');
      if (recorded.meta) names.add('Meta');
      names.add(shortcutKeyLabel(recorded.key));
    } else if (_previewing) {
      if (_shift) names.add('Shift');
      if (_ctrl) names.add('Ctrl');
      if (_alt) names.add('Alt');
      if (_meta) names.add('Meta');
    }
    return [
      for (final name in names)
        DecoratedBox(
          decoration: ShapeDecoration(
            color: scheme.secondaryContainer,
            shape: AppShape.sm,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              name,
              style: AppTextStyle.footnote.of(context, emphasized: true).copyWith(color: scheme.onSecondaryContainer),
            ),
          ),
        ),
    ];
  }
}
