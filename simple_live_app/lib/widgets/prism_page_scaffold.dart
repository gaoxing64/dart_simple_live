import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';

/// 应用统一的 Prism 页面脚手架（顶栏 + 内容区 + 可选返回按钮与操作区）。
///
/// 替代原 Material `Scaffold(appBar: AppBar(...), body: ...)`。
class PrismPageScaffold extends StatelessWidget {
  const PrismPageScaffold({
    super.key,
    this.title,
    this.titleWidget,
    this.leading,
    this.actions = const [],
    this.automaticallyImplyLeading = true,
    this.toolbarHeight = 56,
    this.backgroundColor,
    required this.body,
    this.floatingFooter,
    this.centerTitle = true,
  });

  final String? title;
  final Widget? titleWidget;
  final Widget? leading;
  final List<Widget> actions;
  final bool automaticallyImplyLeading;
  final double toolbarHeight;
  final Color? backgroundColor;
  final Widget body;
  final Widget? floatingFooter;
  final bool centerTitle;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final bg = backgroundColor ?? SurfaceLevel.page.colorOf(scheme);
    final canPop = automaticallyImplyLeading && (ModalRoute.of(context)?.canPop ?? false);

    final topBar = PrismPageAppBar(
      title: title,
      titleWidget: titleWidget,
      leading: leading ??
          (canPop
              ? IconButton(
                  tooltip: '返回',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const GlyphIcon(Glyphs.chevronBack, size: 22),
                )
              : null),
      actions: actions,
      height: toolbarHeight,
      backgroundColor: bg,
      centerTitle: centerTitle,
    );

    return Surface(
      color: bg,
      child: Column(
        children: [
          topBar,
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: floatingFooter == null
                  ? body
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        body,
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: floatingFooter!,
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 统一的 Prism 顶栏（实现 `PreferredSizeWidget`，可直接配合 `CollapsibleTopBarScaffold`）。
class PrismPageAppBar extends StatelessWidget implements PreferredSizeWidget {
  const PrismPageAppBar({
    super.key,
    this.title,
    this.titleWidget,
    this.leading,
    this.actions = const [],
    this.height = 56,
    this.backgroundColor,
    this.centerTitle = true,
    this.titleSpacing = 8,
  });

  final String? title;
  final Widget? titleWidget;
  final Widget? leading;
  final List<Widget> actions;
  final double height;
  final Color? backgroundColor;
  final bool centerTitle;
  final double titleSpacing;

  @override
  Size get preferredSize => Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final topPadding = MediaQuery.paddingOf(context).top;
    final bg = backgroundColor ?? SurfaceLevel.page.colorOf(scheme);
    final titleNode = titleWidget ??
        (title != null
            ? Text(
                title!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.headline.of(context).copyWith(
                      color: scheme.onSurface,
                    ),
              )
            : null);

    Widget content;
    if (centerTitle && titleWidget == null) {
      content = Stack(
        alignment: Alignment.center,
        children: [
          if (leading != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: leading!,
            ),
          if (titleNode != null)
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: (leading != null || actions.isNotEmpty) ? 56 : 16,
              ),
              child: titleNode,
            ),
          if (actions.isNotEmpty)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: actions,
              ),
            ),
        ],
      );
    } else {
      content = Row(
        children: [
          if (leading != null) leading!,
          if (titleNode != null)
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: titleSpacing),
                child: titleNode,
              ),
            )
          else
            const Spacer(),
          ...actions,
        ],
      );
    }

    return ColoredBox(
      color: bg,
      child: Padding(
        padding: EdgeInsets.only(top: topPadding),
        child: SizedBox(
          height: height,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: DefaultTextStyle(
              style: AppTextStyle.headline.of(context),
              child: IconTheme(
                data: IconThemeData(color: scheme.onSurface, size: 22),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 顶栏圆形色调按钮（玻璃模式下自动呈现 LiquidGlass，纯色模式下呈现色调圆底）。
class PrismBarIconButton extends StatelessWidget {
  const PrismBarIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 40,
  });

  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final glass = LiquidGlassScope.of(context);
    final button = PressSurface(
      fill: glass ? AppPalette.transparent : scheme.surfaceContainerHighest,
      shape: AppShape.full,
      onPressed: onPressed,
      child: SizedBox.square(
        dimension: size,
        child: Center(
          child: IconTheme(
            data: IconThemeData(size: 20, color: scheme.onSurface),
            child: icon,
          ),
        ),
      ),
    );
    final wrapped = glass
        ? LiquidGlass(
            style: LiquidGlassStyle.regular(scheme),
            child: button,
          )
        : button;
    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: wrapped);
    }
    return wrapped;
  }
}
