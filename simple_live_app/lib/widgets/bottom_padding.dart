import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:simple_live_app/app/system_ui_inset.dart';

/// 垂直滚动列表底部安全留白：替代在外层包 `SafeArea`，让内容自然滑到系统栏/悬浮底栏下方，
/// 同时保证最后一项不被遮挡。
///
/// 内部集成 [SystemUiBottomInset.resolve]，兼容退出全屏后部分设备不再补报导航条高度的场景。
class BottomPadding extends StatelessWidget {
  const BottomPadding({
    super.key,
    this.minimum = 16,
    this.extra = 0,
  });

  final double minimum;
  final double extra;

  static double of(
    BuildContext context, {
    double minimum = 16,
    double extra = 0,
  }) {
    final mediaQuery = MediaQuery.of(context);
    final systemBar = SystemUiBottomInset.resolve(
      mediaQuery.padding.bottom,
      systemBar: mediaQuery.viewPadding.bottom,
      viewSize: mediaQuery.size,
    );
    final effectiveBottom = math.max(mediaQuery.padding.bottom, systemBar);
    final base = effectiveBottom > minimum ? effectiveBottom : minimum;
    return base + extra;
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(height: of(context, minimum: minimum, extra: extra));
  }
}
