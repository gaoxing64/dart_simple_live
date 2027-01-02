import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/system_ui_inset.dart';
import 'package:simple_live_app/widgets/bar_collapse.dart';
import 'package:simple_live_app/widgets/collapsible_top_bar_scaffold.dart';

import 'indexed_controller.dart';

/// 应用主框架页：全面基于 `prism_ui` 原生导航组件。
///
/// - 竖屏悬浮模式（`navBarStyle == 1`）：`prism_ui` 原生 `NavigationDock`
///   （自动响应 `LiquidGlassScope` 三档：关闭=纯色+融合微动效，通透=单层磨砂，极致=完整折射色散）
/// - 竖屏标准模式（`navBarStyle == 0`）：`prism_ui` 原生 `NavigationBar`
/// - 横屏 / 桌面端：`prism_ui` 原生 `NavigationSidebar`（支持折叠/展开）
class IndexedPage extends StatefulWidget {
  const IndexedPage({super.key});

  @override
  State<IndexedPage> createState() => _IndexedPageState();
}

class _IndexedPageState extends State<IndexedPage> {
  static const double _parallaxFraction = 0.08;
  bool _sidebarExpanded = false;

  IndexedController get controller => Get.find<IndexedController>();

  List<NavigationDestination> get _barDestinations => controller.items
      .map(
        (item) => NavigationDestination(
          icon: GlyphIcon(item.glyph),
          label: item.title,
        ),
      )
      .toList();

  List<NavigationDockDestination> get _dockDestinations => controller.items
      .map(
        (item) => NavigationDockDestination(
          glyph: item.glyph,
          label: item.title,
        ),
      )
      .toList();

  List<SidebarDestination> get _sidebarDestinations => controller.items
      .map(
        (item) => SidebarDestination(
          glyph: item.glyph,
          label: item.title,
        ),
      )
      .toList();

  Widget _buildFloatingNavBar(BuildContext context) {
    return Obx(() {
      final nav = NavigationDock(
        selectedIndex: controller.index.value,
        onSelected: controller.setIndex,
        destinations: _dockDestinations,
      );
      return _withResolvedBottomInset(context, nav);
    });
  }

  Widget _buildDefaultNavBar(BuildContext context) {
    return Obx(() {
      final nav = NavigationBar(
        selectedIndex: controller.index.value,
        onDestinationSelected: controller.setIndex,
        destinations: _barDestinations,
      );
      return _withResolvedBottomInset(context, nav);
    });
  }

  Widget _withResolvedBottomInset(BuildContext context, Widget nav) {
    final mediaQuery = MediaQuery.of(context);
    final bottom = SystemUiBottomInset.resolve(
      mediaQuery.padding.bottom,
      systemBar: mediaQuery.viewPadding.bottom,
      viewSize: mediaQuery.size,
    );
    if (bottom <= mediaQuery.padding.bottom) {
      return nav;
    }
    return MediaQuery(
      data: mediaQuery.copyWith(
        padding: mediaQuery.padding.copyWith(bottom: bottom),
        viewPadding: mediaQuery.viewPadding.copyWith(
          bottom: math.max(mediaQuery.viewPadding.bottom, bottom),
        ),
      ),
      child: nav,
    );
  }

  Widget _buildBottomBar(Widget nav) {
    final settings = AppSettingsController.instance;
    return Obx(() {
      if (!settings.hideBottomBar.value) {
        return nav;
      }
      if (settings.barHideType.value == 0) {
        final show = controller.showBottomBar.value;
        return TweenAnimationBuilder<double>(
          tween: Tween(end: show ? 1.0 : 0.0),
          duration: const Duration(milliseconds: 500),
          curve: Easing.emphasizedDecelerate,
          builder: (_, factor, child) => BarCollapse(
            factor: factor,
            fromTop: false,
            child: child!,
          ),
          child: nav,
        );
      }
      return Obx(
        () => BarCollapse(
          factor: 1 - controller.barOffset.value / kMaxBarOffset,
          fromTop: false,
          child: nav,
        ),
      );
    });
  }

  Widget _buildTransitionPage(Axis axis, int pageIndex, Widget child) {
    return AnimatedBuilder(
      animation: controller.pageController,
      builder: (context, inner) {
        var delta = 0.0;
        final pageController = controller.pageController;
        if (pageController.positions.length == 1 && pageController.position.haveDimensions) {
          final page = pageController.page;
          if (page != null) {
            delta = (page - pageIndex).clamp(-1.0, 1.0);
          }
        }
        final shift = -delta * _parallaxFraction;
        return SlideTransition(
          position: AlwaysStoppedAnimation<Offset>(
            axis == Axis.vertical ? Offset(0, shift) : Offset(shift, 0),
          ),
          child: inner,
        );
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final navBarStyle = AppSettingsController.instance.navBarStyle.value;
      final scheme = context.colorScheme;
      final pageBg = SurfaceLevel.page.colorOf(scheme);
      return OrientationBuilder(
        builder: (context, orientation) {
          final isLandscape = orientation == Orientation.landscape;
          final axis = isLandscape ? Axis.vertical : Axis.horizontal;
          final mediaQuery = MediaQuery.of(context);
          final resolvedBottomInset = isLandscape
              ? mediaQuery.padding.bottom
              : (navBarStyle == 1 ? NavigationDock.insetOf(context) : 80.0 + mediaQuery.padding.bottom);

          final body = NotificationListener<ScrollNotification>(
            onNotification: controller.onScrollNotification,
            child: ColoredBox(
              color: pageBg,
              child: _JumpTransition(
                controller: controller,
                axis: axis,
                child: MediaQuery(
                  data: isLandscape
                      ? mediaQuery
                      : mediaQuery.copyWith(
                          padding: mediaQuery.padding.copyWith(
                            bottom: resolvedBottomInset,
                          ),
                        ),
                  child: Obx(
                    () => PageView(
                      controller: controller.pageController,
                      scrollDirection: axis,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        for (var i = 0; i < controller.pages.length; i++)
                          _buildTransitionPage(
                            axis,
                            i,
                            controller.pages[i],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );

          return Surface(
            color: pageBg,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 保持 body 在横竖屏切换时始终位于同一棵树槽位（Row 第 2 个子项），
                // 避免切换 Row/Stack 导致 PageView 被销毁重挂，触发
                // ScrollController attached to multiple scroll views（Release 下
                // 表现为 StateError: Too many elements -> 错误占位页）。
                Row(
                  children: [
                    // 桌面侧栏 ↔ 移动端过渡：切到移动端时向左收拢并淡出，切回桌面端时从左侧展开。
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: isLandscape ? 1.0 : 0.0),
                      duration: context.motionDuration(const Duration(milliseconds: 280)),
                      curve: Easing.emphasizedDecelerate,
                      builder: (context, t, child) {
                        if (t <= 0.001) {
                          return const SizedBox.shrink();
                        }
                        return IgnorePointer(
                          ignoring: !isLandscape || t < 0.5,
                          child: ClipRect(
                            child: Align(
                              alignment: Alignment.centerRight,
                              widthFactor: t.clamp(0.0, 1.0),
                              child: Opacity(
                                opacity: t.clamp(0.0, 1.0),
                                child: child,
                              ),
                            ),
                          ),
                        );
                      },
                      child: ColoredBox(
                        color: scheme.chromeSurface,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Obx(
                              () => NavigationSidebar(
                                destinations: _sidebarDestinations,
                                selectedIndex: controller.index.value,
                                expanded: _sidebarExpanded,
                                onSelected: controller.setIndex,
                                onToggle: () {
                                  setState(() => _sidebarExpanded = !_sidebarExpanded);
                                },
                              ),
                            ),
                            const _VerticalHairline(),
                          ],
                        ),
                      ),
                    ),
                    Expanded(child: body),
                  ],
                ),
                // 移动端底栏 ↔ 桌面端过渡：切到移动端时从底部弹出，切回桌面端时向下收回。
                Align(
                  alignment: Alignment.bottomCenter,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: isLandscape ? 0.0 : 1.0),
                    duration: context.motionDuration(const Duration(milliseconds: 300)),
                    curve: Easing.emphasizedDecelerate,
                    builder: (context, t, child) {
                      if (t <= 0.001) {
                        return const SizedBox.shrink();
                      }
                      return IgnorePointer(
                        ignoring: isLandscape || t < 0.5,
                        child: FractionalTranslation(
                          translation: Offset(0, 1.0 - t.clamp(0.0, 1.0)),
                          child: Opacity(
                            opacity: t.clamp(0.0, 1.0),
                            child: child,
                          ),
                        ),
                      );
                    },
                    child: _buildBottomBar(
                      switch (navBarStyle) {
                        1 => _buildFloatingNavBar(context),
                        _ => _buildDefaultNavBar(context),
                      },
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    });
  }
}

class _VerticalHairline extends StatelessWidget {
  const _VerticalHairline();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Divider.colorOf(context),
      child: const SizedBox(width: 0.5, height: double.infinity),
    );
  }
}

class _JumpTransition extends StatefulWidget {
  const _JumpTransition({
    required this.controller,
    required this.axis,
    required this.child,
  });

  final IndexedController controller;
  final Axis axis;
  final Widget child;

  @override
  State<_JumpTransition> createState() => _JumpTransitionState();
}

class _JumpTransitionState extends State<_JumpTransition> with SingleTickerProviderStateMixin {
  static const double _minOpacity = 0.0;
  static const double _minScale = 0.975;

  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
    value: 1,
  );

  late final Animation<double> _progress = CurvedAnimation(
    parent: _animation,
    curve: Easing.emphasizedDecelerate,
  );

  Worker? _jumpWorker;
  Offset _travel = Offset.zero;

  void _onJump(int _) {
    final sign = widget.controller.jumpDirection.value;
    const magnitude = _IndexedPageState._parallaxFraction;
    _travel = widget.axis == Axis.vertical ? Offset(0, sign * magnitude) : Offset(sign * magnitude, 0);
    _animation.forward(from: 0);
  }

  @override
  void initState() {
    super.initState();
    _jumpWorker = ever<int>(widget.controller.jumpTick, _onJump);
  }

  @override
  void dispose() {
    _jumpWorker?.dispose();
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _progress,
      builder: (context, child) {
        final progress = _progress.value;
        return Opacity(
          opacity: _minOpacity + (1 - _minOpacity) * progress,
          child: Transform.scale(
            scale: _minScale + (1 - _minScale) * progress,
            child: FractionalTranslation(
              translation: _travel * (1 - progress),
              child: child!,
            ),
          ),
        );
      },
      child: _WheelBarFallback(
        controller: widget.controller,
        child: widget.child,
      ),
    );
  }
}

class _WheelBarFallback extends StatelessWidget {
  final IndexedController controller;
  final Widget child;

  const _WheelBarFallback({
    required this.controller,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: (event) {
        if (event is! PointerScrollEvent) {
          return;
        }
        final delta = event.scrollDelta.dy;
        if (delta == 0) {
          return;
        }
        GestureBinding.instance.pointerSignalResolver.register(
          event,
          (_) => controller.onWheelUnconsumed(delta),
        );
      },
      child: child,
    );
  }
}
