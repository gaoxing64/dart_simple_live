import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';

/// 统一的 Prism 顶栏液态融合展开搜索栏（基于 `GooSurface` + `GooPane` + `SearchField`）。
///
/// - 折叠态：右侧渲染圆形 `🔍` 色调按钮（可选与右侧其他圆钮共享同一 `GooSurface`）；
/// - 展开态：`🔍` 胶囊按平滑弹性曲线向左延展为 `SearchField`（内置 `Glyphs.clearField`
///   一键清除按钮），右侧在同一 `GooSurface` 内液态分离出一枚圆形 `✕` 收起按钮；
/// - 液态玻璃开启时自动使用 `LiquidGlassStyle.regular`，关闭时降格为莫奈纯色并保留全部融合动效。
class PrismExpandingSearchBar extends StatefulWidget {
  const PrismExpandingSearchBar({
    super.key,
    required this.expanded,
    required this.controller,
    required this.onOpen,
    required this.onClose,
    this.focusNode,
    this.hintText = '搜索',
    this.onChanged,
    this.onSubmitted,
    this.fieldKey,
    this.fieldTrailing,
    this.collapsedTrailingActions = const [],
    this.buttonSize = 40.0,
    this.maxExpandedWidth,
    this.openTooltip = '搜索',
    this.closeTooltip = '收起搜索',
  });

  final bool expanded;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final VoidCallback onOpen;
  final VoidCallback onClose;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;
  final Key? fieldKey;

  /// 搜索框内部尾部附加控件（例如首页的「房间 / 主播」模式切换胶囊）。
  /// 会排在 `SearchField` 内置一键清除按钮（`clearField`）之前。
  final Widget? fieldTrailing;

  /// 折叠态排在搜索按钮右侧的兄弟动作按钮（展开时自动向右收起让位）。
  final List<Widget> collapsedTrailingActions;

  final double buttonSize;

  /// 展开后整个搜索栏（输入框 + 关闭按钮）的最大宽度；`null` 表示占满可用宽度。
  final double? maxExpandedWidth;

  final String openTooltip;
  final String closeTooltip;

  @override
  State<PrismExpandingSearchBar> createState() => _PrismExpandingSearchBarState();
}

class _PrismExpandingSearchBarState extends State<PrismExpandingSearchBar> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: widget.expanded ? 1.0 : 0.0,
  );
  late final Animation<double> _expandCurve = CurvedAnimation(
    parent: _anim,
    curve: Easing.emphasizedDecelerate,
    reverseCurve: Curves.easeInCubic,
  );

  FocusNode? _ownedFocusNode;
  FocusNode get _focusNode => widget.focusNode ?? (_ownedFocusNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    if (widget.expanded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.expanded) {
          _focusNode.requestFocus();
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant PrismExpandingSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.expanded != oldWidget.expanded) {
      final instant = MediaQuery.disableAnimationsOf(context);
      if (widget.expanded) {
        if (instant) {
          _anim.value = 1.0;
        } else {
          _anim.forward();
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && widget.expanded) {
            _focusNode.requestFocus();
          }
        });
      } else {
        _focusNode.unfocus();
        if (instant) {
          _anim.value = 0.0;
        } else {
          _anim.reverse();
        }
      }
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    _ownedFocusNode?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final glass = LiquidGlassScope.of(context);
    final surfaceColor = context.raisedSurfaceLevel.colorOf(scheme);
    final buttonSize = widget.buttonSize;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxAvailable = constraints.hasBoundedWidth && constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : (widget.maxExpandedWidth ?? 360.0);
        final targetTotalWidth =
            widget.maxExpandedWidth == null ? maxAvailable : maxAvailable.clamp(buttonSize, widget.maxExpandedWidth!);
        final closeGap = 8.0;
        final expandedFieldWidth = (targetTotalWidth - buttonSize - closeGap).clamp(buttonSize, targetTotalWidth);

        return AnimatedBuilder(
          animation: _expandCurve,
          builder: (context, _) {
            final t = _expandCurve.value.clamp(0.0, 1.0);
            final showField = widget.expanded || t > 0.02;
            final showClose = widget.expanded || t > 0.02;
            final showCollapsedActions = t < 0.98 && widget.collapsedTrailingActions.isNotEmpty;
            final fieldWidth = lerpDouble(buttonSize, expandedFieldWidth, t)!;
            final closeSlotWidth = (buttonSize + closeGap) * t;

            return Align(
              alignment: Alignment.centerRight,
              child: GooSurface(
                glass: glass ? LiquidGlassStyle.regular(scheme) : null,
                color: surfaceColor,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 主搜索胶囊：折叠态为圆形 🔍，展开态向右锚定、向左延展为 SearchField。
                    // 内部用 ClipRRect + OverflowBox 固定按目标宽排版，确保展开/收起任意帧零溢出。
                    ElasticPress(
                      child: ElasticHover(
                        child: GooPane(
                          child: SizedBox(
                            width: fieldWidth,
                            height: buttonSize,
                            child: showField
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(buttonSize / 2),
                                    child: Stack(
                                      alignment: Alignment.centerLeft,
                                      children: [
                                        OverflowBox(
                                          alignment: Alignment.centerLeft,
                                          minWidth: expandedFieldWidth,
                                          maxWidth: expandedFieldWidth,
                                          minHeight: buttonSize,
                                          maxHeight: buttonSize,
                                          child: Opacity(
                                            opacity: ((t - 0.1) / 0.9).clamp(0.0, 1.0),
                                            child: IgnorePointer(
                                              ignoring: !widget.expanded,
                                              child: KeyedSubtree(
                                                key: widget.fieldKey,
                                                child: SearchField(
                                                  controller: widget.controller,
                                                  focusNode: _focusNode,
                                                  autofocus: widget.expanded,
                                                  height: buttonSize,
                                                  fill: AppPalette.transparent,
                                                  hintText: widget.hintText,
                                                  onChanged: widget.onChanged,
                                                  onSubmitted: widget.onSubmitted,
                                                  trailing: widget.fieldTrailing,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        if (t < 0.35)
                                          IgnorePointer(
                                            child: Opacity(
                                              opacity: (1.0 - t / 0.35).clamp(0.0, 1.0),
                                              child: SizedBox.square(
                                                dimension: buttonSize,
                                                child: Center(
                                                  child: GlyphIcon(
                                                    Glyphs.search,
                                                    size: 20,
                                                    color: scheme.onSurface,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  )
                                : Tooltip(
                                    message: widget.openTooltip,
                                    child: PressSurface(
                                      fill: AppPalette.transparent,
                                      shape: AppShape.full,
                                      look: PressLook.none,
                                      onPressed: () {
                                        AppHaptics.selection();
                                        widget.onOpen();
                                      },
                                      child: SizedBox.square(
                                        dimension: buttonSize,
                                        child: Center(
                                          child: GlyphIcon(
                                            Glyphs.search,
                                            size: 20,
                                            color: scheme.onSurface,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                    // 展开态右侧分离出的圆形 ✕ 收起按钮：用 OverflowBox 保持完整正圆尺寸，
                    // 让 GooSurface 在间距 < 8dp 时自然拉出液态粘连颈部并弹离。
                    if (showClose)
                      SizedBox(
                        width: closeSlotWidth,
                        height: buttonSize,
                        child: OverflowBox(
                          alignment: Alignment.centerRight,
                          minWidth: buttonSize,
                          maxWidth: buttonSize,
                          minHeight: buttonSize,
                          maxHeight: buttonSize,
                          child: Transform.scale(
                            scale: lerpDouble(0.7, 1.0, t)!,
                            child: IgnorePointer(
                              ignoring: !widget.expanded,
                              child: ElasticPress(
                                child: ElasticHover(
                                  child: GooPane(
                                    child: Tooltip(
                                      message: widget.closeTooltip,
                                      child: PressSurface(
                                        fill: AppPalette.transparent,
                                        shape: AppShape.full,
                                        look: PressLook.none,
                                        onPressed: () {
                                          AppHaptics.selection();
                                          widget.onClose();
                                        },
                                        child: SizedBox.square(
                                          dimension: buttonSize,
                                          child: Center(
                                            child: Opacity(
                                              opacity: ((t - 0.25) / 0.75).clamp(0.0, 1.0),
                                              child: GlyphIcon(
                                                Glyphs.close,
                                                size: 18,
                                                color: scheme.onSurface,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    // 折叠态右侧兄弟按钮（例如关注页的排序 / 更多），搜索展开时平滑向右收起让位。
                    if (showCollapsedActions)
                      ClipRect(
                        child: Align(
                          alignment: Alignment.centerRight,
                          widthFactor: (1.0 - t).clamp(0.0, 1.0),
                          child: Opacity(
                            opacity: (1.0 - t * 1.4).clamp(0.0, 1.0),
                            child: IgnorePointer(
                              ignoring: widget.expanded,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (final action in widget.collapsedTrailingActions) ...[
                                    const SizedBox(width: 8),
                                    action,
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// 配合 [PrismExpandingSearchBar.collapsedTrailingActions] 使用的 `GooPane` 圆形色调动作按钮。
class PrismGooCircleButton extends StatelessWidget {
  const PrismGooCircleButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 40.0,
  });

  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final button = ElasticPress(
      enabled: onPressed != null,
      child: ElasticHover(
        child: GooPane(
          child: PressSurface(
            fill: AppPalette.transparent,
            shape: AppShape.full,
            look: PressLook.none,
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
          ),
        ),
      ),
    );
    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}
