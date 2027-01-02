import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/scroll_behavior.dart';

/// 应用级滚动行为：继承 `prism_ui` 的 `BaseScrollBehavior`（放开桌面鼠标拖拽与自适应弹性滚动条）。
class AppScrollBehavior extends BaseScrollBehavior {
  const AppScrollBehavior({super.scrollbarPadding});

  static final Set<PointerDeviceKind> _allDragDevices = Set.unmodifiable(PointerDeviceKind.values);

  @override
  Set<PointerDeviceKind> get dragDevices => _allDragDevices;
}

/// 让**滚轮**滚动也带过渡动画的 [ScrollController]。
class SmoothWheelScrollController extends ScrollController {
  SmoothWheelScrollController({
    super.initialScrollOffset,
    super.keepScrollOffset,
    super.debugLabel,
  });

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    return SmoothWheelScrollPosition(
      physics: physics,
      context: context,
      oldPosition: oldPosition,
      initialPixels: initialScrollOffset,
      keepScrollOffset: keepScrollOffset,
    );
  }
}

/// 把滚轮的「瞬时跳」改成「动画滚」。
class SmoothWheelScrollPosition extends ScrollPositionWithSingleContext {
  SmoothWheelScrollPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
  });

  double? _wheelTarget;

  static int _wheelAnimatingCount = 0;
  static bool get isWheelAnimating => _wheelAnimatingCount > 0;

  static const Duration wheelStepDuration = Duration(milliseconds: 180);

  static void Function(double delta)? onWheelUnconsumed;

  @override
  void pointerScroll(double delta) {
    if (delta == 0) {
      _wheelTarget = null;
      super.pointerScroll(delta);
      return;
    }

    final double base = _wheelTarget ?? pixels;
    final double raw = base + delta;
    final double target = clampDouble(
      raw,
      minScrollExtent,
      maxScrollExtent,
    );
    if (raw != target && _isVertical) {
      onWheelUnconsumed?.call(raw - target);
    }
    if (target == pixels) {
      return;
    }
    _wheelTarget = target;
    updateUserScrollDirection(
      -delta > 0.0 ? ScrollDirection.forward : ScrollDirection.reverse,
    );
    _wheelAnimatingCount++;
    animateTo(
      target,
      duration: wheelStepDuration,
      curve: Curves.easeOutCubic,
    ).whenComplete(() {
      _wheelAnimatingCount--;
      if (_wheelTarget == target) {
        _wheelTarget = null;
      }
    });
  }

  bool get _isVertical => axisDirection == AxisDirection.up || axisDirection == AxisDirection.down;
}
