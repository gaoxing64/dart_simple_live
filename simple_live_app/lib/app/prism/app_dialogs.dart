import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';

typedef PrismTextValidate = bool Function(String text);

/// 多行文本编辑对话框条目模型。
class PrismTextEditItem {
  const PrismTextEditItem({
    required this.key,
    required this.label,
    this.value = '',
    this.hintText,
    this.obscureText = false,
    this.allowToggleObscure = false,
    this.keyboardType,
    this.enableSuggestions = true,
    this.enableIMEPersonalizedLearning = true,
    this.validate,
  });

  final String key;
  final String label;
  final String value;
  final String? hintText;
  final bool obscureText;
  final bool allowToggleObscure;
  final TextInputType? keyboardType;
  final bool enableSuggestions;
  final bool enableIMEPersonalizedLearning;
  final PrismTextValidate? validate;
}

/// 基于 `prism_ui` 原生对话框与抽屉的通用弹窗集合。
///
/// 开液态玻璃时自动渲染真实液态玻璃 + 边缘高光 + `ElasticPress` 弹性反馈；
/// 关液态玻璃时自动降级为纯色悬浮卡片，保留同等微动效。
abstract final class AppDialogs {
  static BuildContext get _context => AppRouter.context;

  static Future<bool> showAlert(
    String content, {
    BuildContext? context,
    String title = '',
    String confirm = '',
    String cancel = '',
    bool selectable = false,
    bool destructive = false,
    List<Widget>? actions,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final ctx = context ?? _context;
    final result = await showFloatingDialog<bool>(
      context: ctx,
      child: AlertDialog(
        title: title,
        destructive: destructive,
        actions: [
          ...?actions,
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(cancel.isEmpty ? '取消' : cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(confirm.isEmpty ? '确定' : confirm),
          ),
        ],
        child: selectable ? SelectableText(content) : Text(content),
      ),
    );
    return result ?? false;
  }

  static Future<bool> showMessage(
    String content, {
    BuildContext? context,
    String title = '',
    String confirm = '',
    bool selectable = false,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final ctx = context ?? _context;
    final result = await showFloatingDialog<bool>(
      context: ctx,
      child: AlertDialog(
        title: title,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(confirm.isEmpty ? '确定' : confirm),
          ),
        ],
        child: selectable ? SelectableText(content) : Text(content),
      ),
    );
    return result ?? false;
  }

  static Future<String?> showEditText(
    String content, {
    BuildContext? context,
    String title = '',
    String? hintText,
    String confirm = '',
    String cancel = '',
    PrismTextValidate? validate,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final ctx = context ?? _context;
    final controller = TextEditingController(text: content);
    void submit(BuildContext dialogContext) {
      if (validate != null && !validate(controller.text)) {
        return;
      }
      Navigator.of(dialogContext).pop(controller.text);
    }

    final result = await showFloatingDialog<String>(
      context: ctx,
      child: Builder(
        builder: (dialogContext) => AlertDialog(
          title: title,
          hasFields: true,
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(cancel.isEmpty ? '取消' : cancel),
            ),
            TextButton(
              onPressed: () => submit(dialogContext),
              child: Text(confirm.isEmpty ? '确定' : confirm),
            ),
          ],
          child: TextField(
            controller: controller,
            textInputAction: TextInputAction.done,
            autocorrect: false,
            autofocus: true,
            onSubmitted: (_) => submit(dialogContext),
            decoration: InputDecoration(hintText: hintText ?? title),
          ),
        ),
      ),
    );
    controller.dispose();
    return result;
  }

  static Future<Map<String, String>?> showEditTexts(
    List<PrismTextEditItem> items, {
    BuildContext? context,
    String title = '',
    String confirm = '',
    String cancel = '',
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final ctx = context ?? _context;
    final controllers = items.map((item) => TextEditingController(text: item.value)).toList();
    final obscured = items.map((item) => item.obscureText).toList();
    void submit(BuildContext dialogContext) {
      for (var i = 0; i < items.length; i++) {
        final validate = items[i].validate;
        if (validate != null && !validate(controllers[i].text)) {
          return;
        }
      }
      Navigator.of(dialogContext).pop({
        for (var i = 0; i < items.length; i++) items[i].key: controllers[i].text,
      });
    }

    final result = await showFloatingDialog<Map<String, String>>(
      context: ctx,
      child: StatefulBuilder(
        builder: (dialogContext, setState) {
          return AlertDialog(
            title: title,
            hasFields: true,
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(cancel.isEmpty ? '取消' : cancel),
              ),
              TextButton(
                onPressed: () => submit(dialogContext),
                child: Text(confirm.isEmpty ? '确定' : confirm),
              ),
            ],
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
                    child: Text(
                      items[i].label,
                      style: AppTextStyle.caption1.of(dialogContext).copyWith(
                            color: dialogContext.colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                  TextField(
                    controller: controllers[i],
                    autofocus: i == 0,
                    obscureText: obscured[i],
                    keyboardType: items[i].keyboardType,
                    autocorrect: false,
                    enableSuggestions: items[i].enableSuggestions,
                    enableIMEPersonalizedLearning: items[i].enableIMEPersonalizedLearning,
                    textInputAction: i == items.length - 1 ? TextInputAction.done : TextInputAction.next,
                    onSubmitted: i == items.length - 1 ? (_) => submit(dialogContext) : null,
                    decoration: InputDecoration(
                      hintText: items[i].hintText,
                      suffixIcon: items[i].allowToggleObscure
                          ? IconButton(
                              tooltip: obscured[i] ? '显示内容' : '隐藏内容',
                              icon: Icon(
                                obscured[i] ? AppIcons.visibilityOff : AppIcons.visibility,
                                size: 20,
                              ),
                              onPressed: () => setState(() => obscured[i] = !obscured[i]),
                            )
                          : null,
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
    for (final c in controllers) {
      c.dispose();
    }
    return result;
  }

  static Future<T?> showOption<T>(
    List<T> contents,
    T value, {
    BuildContext? context,
    String title = '',
  }) {
    return showMapOption<T>(
      {for (final item in contents) item: item.toString()},
      value,
      context: context,
      title: title,
    );
  }

  static Future<T?> showMapOption<T>(
    Map<T, String> contents,
    T value, {
    BuildContext? context,
    String title = '',
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final ctx = context ?? _context;
    return showFloatingDialog<T>(
      context: ctx,
      child: Builder(
        builder: (dialogContext) {
          final scheme = dialogContext.colorScheme;
          return AlertDialog(
            title: title,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('取消'),
              ),
            ],
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final entry in contents.entries)
                  Card(
                    fill: entry.key == value ? scheme.primary.withValues(alpha: 0.12) : AppPalette.transparent,
                    // 与 AlertDialog 底部胶囊按钮（horizontal: 16, radius: 24）及 34dp 外框保持视觉一致。
                    radius: AppCorner.xl,
                    onPressed: () {
                      AppHaptics.selection();
                      Navigator.of(dialogContext).pop(entry.key);
                    },
                    child: ListRow(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      title: Text(
                        entry.value,
                        style: AppTextStyle.subheadline
                            .of(
                              dialogContext,
                              emphasized: entry.key == value,
                            )
                            .copyWith(
                              color: entry.key == value ? scheme.primary : scheme.onSurface,
                            ),
                      ),
                      trailing: entry.key == value
                          ? GlyphIcon(
                              Glyphs.check,
                              size: 18,
                              color: scheme.primary,
                            )
                          : null,
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  static Future<T?> showHelp<T>({
    BuildContext? context,
    required List<Widget> content,
    String title = '帮助',
    List<Widget>? actions,
  }) {
    final ctx = context ?? _context;
    return showFloatingDialog<T>(
      context: ctx,
      child: Builder(
        builder: (dialogContext) => AlertDialog(
          title: title,
          actions: actions ??
              [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('确定'),
                ),
              ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: content,
          ),
        ),
      ),
    );
  }

  static Future<void> showAbout({
    BuildContext? context,
    required String name,
    required String version,
    String? tagline,
    Widget? icon,
  }) {
    final ctx = context ?? _context;
    return showFloatingDialog<void>(
      context: ctx,
      child: Builder(
        builder: (dialogContext) => AlertDialog(
          title: name,
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('关闭'),
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (icon != null) ...[
                icon,
                const SizedBox(height: 12),
              ],
              Text(
                version,
                style: AppTextStyle.footnote.of(dialogContext).copyWith(
                      color: dialogContext.colorScheme.onSurfaceVariant,
                      fontFeatures: kTabularFigures,
                    ),
              ),
              if (tagline != null && tagline.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  tagline,
                  style: AppTextStyle.subheadline.of(dialogContext),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// 底部 / 侧边自适应弹出面板（基于 `prism_ui` 原生 `showSheet`）。
  static Future<T?> showAdaptiveSheet<T>({
    BuildContext? context,
    required String title,
    Widget? titleTrailing,
    required Widget child,
    double? maxWidth,
    double? maxHeight,
  }) {
    FocusManager.instance.primaryFocus?.unfocus();
    final ctx = context ?? _context;
    final viewHeight = MediaQuery.maybeSizeOf(ctx)?.height ?? 0;
    final detents = (maxHeight != null && maxHeight > 0 && viewHeight > 0)
        ? <double>[(maxHeight / viewHeight).clamp(0.25, 0.95)]
        : snapSheetDetents;
    Widget buildSheetBody(BuildContext sheetContext) {
      final scheme = sheetContext.colorScheme;
      final content = AppBarClearance(
        child: Padding(
          padding: EdgeInsets.only(
            bottom: BottomPadding.of(sheetContext, minimum: 12),
          ),
          child: child,
        ),
      );
      return PrismScaffold(
        bar: SheetBar(
          title: Row(
            children: [
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.headline.of(sheetContext),
                ),
              ),
              if (titleTrailing != null) ...[
                const SizedBox(width: 8),
                titleTrailing,
              ],
            ],
          ),
          actions: [
            IconButton(
              tooltip: '关闭',
              onPressed: () => Navigator.of(sheetContext).pop(),
              icon: GlyphIcon(
                Glyphs.close,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        body: (maxHeight != null && maxHeight > 0)
            ? ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHeight),
                child: content,
              )
            : content,
      );
    }

    if (maxHeight != null && maxHeight > 0) {
      // 显式传入 maxHeight（如竖屏/折叠屏直播间避开视频区）时必须强制走底部抽屉，
      // 避免 width >= 600 被 prism_ui 的 showSheet 升级为全高 SideSheet 覆盖画面。
      return sheetNavigatorOf(ctx).push(
        SnapSheetRoute<T>(
          builder: (_, __) => Builder(builder: buildSheetBody),
          detents: detents,
          fitsContent: true,
          sheetBarrierColor: ctx.colorScheme.modalScrim,
          barrierLabel: '关闭',
        ),
      );
    }
    return showSheet<T>(
      context: ctx,
      props: SheetProps(
        sideMaxWidth: maxWidth ?? 520,
        detents: detents,
      ),
      builder: buildSheetBody,
    );
  }
}

/// 轻量弹窗顶栏（供 `showAdaptiveSheet` 使用）。
class SheetBar extends StatelessWidget implements PreferredSizeWidget {
  const SheetBar({
    super.key,
    required this.title,
    this.actions = const [],
  });

  final Widget title;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(sheetToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: sheetToolbarHeight,
      child: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(child: title),
                  ...actions,
                ],
              ),
            ),
          ),
          const Divider(height: 1),
        ],
      ),
    );
  }
}
