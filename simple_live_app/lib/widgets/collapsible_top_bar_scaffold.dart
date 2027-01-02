import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/widgets/bar_collapse.dart';

abstract class TopBarCollapseSource {
  RxBool get showTopBar;

  RxDouble get barOffset;
}

const double kMaxBarOffset = 56;

/// 顶栏可收起的 Prism 脚手架（纯绘制平移+裁剪，零重排）。
class CollapsibleTopBarScaffold extends StatelessWidget {
  const CollapsibleTopBarScaffold({
    super.key,
    required this.appBar,
    required this.body,
    required this.collapseSource,
  });

  final PreferredSizeWidget appBar;
  final Widget body;
  final TopBarCollapseSource collapseSource;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final bg = SurfaceLevel.page.colorOf(scheme);
    return Obx(() {
      final settings = AppSettingsController.instance;
      if (!settings.hideTopBar.value) {
        return Surface(
          color: bg,
          child: Column(
            children: [
              appBar,
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: PrimaryScrollController.none(child: body),
                ),
              ),
            ],
          ),
        );
      }
      final indexed = collapseSource;
      if (settings.barHideType.value == 0) {
        return TweenAnimationBuilder<double>(
          tween: Tween(end: indexed.showTopBar.value ? 1.0 : 0.0),
          duration: const Duration(milliseconds: 500),
          curve: Easing.emphasizedDecelerate,
          builder: (_, factor, __) => _CollapsibleLayout(
            factor: factor,
            appBar: appBar,
            body: body,
            barOpacity: indexed.showTopBar.value ? 1.0 : 0.0,
          ),
        );
      }
      return Obx(
        () => _CollapsibleLayout(
          factor: 1 - indexed.barOffset.value / kMaxBarOffset,
          appBar: appBar,
          body: body,
        ),
      );
    });
  }
}

class _CollapsibleLayout extends StatelessWidget {
  const _CollapsibleLayout({
    required this.factor,
    required this.appBar,
    required this.body,
    this.barOpacity,
  });

  final double factor;
  final PreferredSizeWidget appBar;
  final Widget body;
  final double? barOpacity;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final statusBarHeight = MediaQuery.paddingOf(context).top;
    final barHeight = appBar.preferredSize.height;
    assert(
      barHeight == kMaxBarOffset,
      '顶栏高度($barHeight)必须等于 kMaxBarOffset($kMaxBarOffset)',
    );

    final content = Positioned(
      left: 0,
      right: 0,
      top: statusBarHeight + barHeight,
      bottom: -barHeight,
      child: Transform.translate(
        offset: Offset(0, -(1 - factor) * barHeight),
        child: PrimaryScrollController.none(child: body),
      ),
    );

    Widget bar = _StripPrimary(appBar);
    if (barOpacity != null) {
      bar = AnimatedOpacity(
        duration: const Duration(milliseconds: 300),
        opacity: barOpacity!,
        child: bar,
      );
    }
    final topBar = Positioned(
      left: 0,
      right: 0,
      top: statusBarHeight,
      height: barHeight,
      child: BarCollapse(
        factor: factor,
        fromTop: true,
        child: bar,
      ),
    );

    return Surface(
      color: SurfaceLevel.page.colorOf(scheme),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [content, topBar],
      ),
    );
  }
}

class _StripPrimary extends StatelessWidget {
  const _StripPrimary(this.appBar);

  final PreferredSizeWidget appBar;

  @override
  Widget build(BuildContext context) {
    return MediaQuery.removePadding(
      context: context,
      removeTop: true,
      child: appBar,
    );
  }
}
