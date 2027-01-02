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
    this.loading = false,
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
  final bool loading;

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
              ? PrismBarIconButton(
                  tooltip: '返回',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const GlyphIcon(Glyphs.chevronBack, size: 20),
                )
              : null),
      actions: actions,
      height: toolbarHeight,
      backgroundColor: bg,
      centerTitle: centerTitle,
      loading: loading,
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
    this.loading = false,
  });

  final String? title;
  final Widget? titleWidget;
  final Widget? leading;
  final List<Widget> actions;
  final double height;
  final Color? backgroundColor;
  final bool centerTitle;
  final double titleSpacing;
  final bool loading;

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
          child: Stack(
            children: [
              Positioned.fill(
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
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: LoadingBar(active: loading),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 顶栏圆形色调按钮（接入 `ElasticPress` + `ElasticHover` 弹性微动效；
/// 玻璃模式下自动呈现 `LiquidGlass`，纯色模式下自动降格为莫奈纯色圆底）。
class PrismBarIconButton extends StatefulWidget {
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
  State<PrismBarIconButton> createState() => _PrismBarIconButtonState();
}

class _PrismBarIconButtonState extends State<PrismBarIconButton> {
  final ValueNotifier<int?> _pointer = ValueNotifier<int?>(null);

  @override
  void dispose() {
    _pointer.dispose();
    super.dispose();
  }

  void _onPointerDown(PointerDownEvent event) {
    if (widget.onPressed != null && _pointer.value == null) {
      _pointer.value = event.pointer;
    }
  }

  void _onPointerEnd(PointerEvent event) {
    if (_pointer.value == event.pointer) {
      _pointer.value = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final glass = LiquidGlassScope.of(context);
    final enabled = widget.onPressed != null;
    final button = PressSurface(
      fill: glass ? AppPalette.transparent : context.raisedSurfaceLevel.colorOf(scheme),
      shape: AppShape.full,
      look: PressLook.none,
      onPressed: widget.onPressed,
      child: SizedBox.square(
        dimension: widget.size,
        child: Center(
          child: IconTheme(
            data: IconThemeData(
              size: 20,
              color: enabled ? scheme.onSurface : scheme.onSurface.withValues(alpha: 0.38),
            ),
            child: widget.icon,
          ),
        ),
      ),
    );
    final surfaced = glass
        ? Listener(
            onPointerDown: _onPointerDown,
            onPointerUp: _onPointerEnd,
            onPointerCancel: _onPointerEnd,
            child: ValueListenableBuilder<int?>(
              valueListenable: _pointer,
              builder: (_, pointer, child) => LiquidGlass(
                style: LiquidGlassStyle.regular(scheme),
                pressed: pointer != null,
                child: child,
              ),
              child: button,
            ),
          )
        : button;
    final animated = ElasticPress(
      enabled: enabled,
      child: ElasticHover(child: surfaced),
    );
    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      return Tooltip(message: widget.tooltip!, child: animated);
    }
    return animated;
  }
}
