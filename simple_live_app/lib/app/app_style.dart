import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/system_ui_inset.dart';

/// 全局布局间距、圆角与栅格计算常量（纯 Widgets，零 Material 依赖）。
class AppStyle {
  /// 圆形图标按钮的统一直径。
  static const double kIconButtonSize = 40;

  /// 宽度驱动网格的列数上限，与首页同值。
  static const int kGridMaxColumns = 12;

  /// 宽度驱动网格的列数：`width ~/ itemWidth`，下限 [minCount]、上限 [maxCount]。
  static int gridRowCount(
    double width, {
    required double itemWidth,
    required int minCount,
    int maxCount = kGridMaxColumns,
  }) {
    return (width ~/ itemWidth).clamp(minCount, maxCount);
  }

  static const vGap4 = SizedBox(height: 4);
  static const vGap8 = SizedBox(height: 8);
  static const vGap12 = SizedBox(height: 12);
  static const vGap16 = SizedBox(height: 16);
  static const vGap24 = SizedBox(height: 24);
  static const vGap32 = SizedBox(height: 32);
  static const vGap48 = SizedBox(height: 48);

  static const hGap4 = SizedBox(width: 4);
  static const hGap8 = SizedBox(width: 8);
  static const hGap12 = SizedBox(width: 12);
  static const hGap16 = SizedBox(width: 16);
  static const hGap24 = SizedBox(width: 24);
  static const hGap32 = SizedBox(width: 32);
  static const hGap48 = SizedBox(width: 48);

  static const edgeInsetsH4 = EdgeInsets.symmetric(horizontal: 4);
  static const edgeInsetsH8 = EdgeInsets.symmetric(horizontal: 8);
  static const edgeInsetsH12 = EdgeInsets.symmetric(horizontal: 12);
  static const edgeInsetsH16 = EdgeInsets.symmetric(horizontal: 16);
  static const edgeInsetsH20 = EdgeInsets.symmetric(horizontal: 20);
  static const edgeInsetsH24 = EdgeInsets.symmetric(horizontal: 24);

  static const edgeInsetsV4 = EdgeInsets.symmetric(vertical: 4);
  static const edgeInsetsV8 = EdgeInsets.symmetric(vertical: 8);
  static const edgeInsetsV12 = EdgeInsets.symmetric(vertical: 12);
  static const edgeInsetsV24 = EdgeInsets.symmetric(vertical: 24);

  static const edgeInsetsA4 = EdgeInsets.all(4);
  static const edgeInsetsA8 = EdgeInsets.all(8);
  static const edgeInsetsA12 = EdgeInsets.all(12);
  static const edgeInsetsA16 = EdgeInsets.all(16);
  static const edgeInsetsA20 = EdgeInsets.all(20);
  static const edgeInsetsA24 = EdgeInsets.all(24);

  static const edgeInsetsR4 = EdgeInsets.only(right: 4);
  static const edgeInsetsR8 = EdgeInsets.only(right: 8);
  static const edgeInsetsR12 = EdgeInsets.only(right: 12);
  static const edgeInsetsR16 = EdgeInsets.only(right: 16);
  static const edgeInsetsR20 = EdgeInsets.only(right: 20);
  static const edgeInsetsR24 = EdgeInsets.only(right: 24);

  static const edgeInsetsL4 = EdgeInsets.only(left: 4);
  static const edgeInsetsL8 = EdgeInsets.only(left: 8);
  static const edgeInsetsL12 = EdgeInsets.only(left: 12);
  static const edgeInsetsL16 = EdgeInsets.only(left: 16);
  static const edgeInsetsL20 = EdgeInsets.only(left: 20);
  static const edgeInsetsL24 = EdgeInsets.only(left: 24);

  static const edgeInsetsT4 = EdgeInsets.only(top: 4);
  static const edgeInsetsT8 = EdgeInsets.only(top: 8);
  static const edgeInsetsT12 = EdgeInsets.only(top: 12);
  static const edgeInsetsT24 = EdgeInsets.only(top: 24);

  static const edgeInsetsB4 = EdgeInsets.only(bottom: 4);
  static const edgeInsetsB8 = EdgeInsets.only(bottom: 8);
  static const edgeInsetsB12 = EdgeInsets.only(bottom: 12);
  static const edgeInsetsB24 = EdgeInsets.only(bottom: 24);

  static const radius4 = BorderRadius.all(Radius.circular(4));
  static const radius8 = BorderRadius.all(Radius.circular(8));
  static const radius12 = BorderRadius.all(Radius.circular(12));
  static const radius16 = BorderRadius.all(Radius.circular(16));
  static const radius20 = BorderRadius.all(Radius.circular(20));
  static const radius24 = BorderRadius.all(Radius.circular(24));
  static const radius28 = BorderRadius.all(Radius.circular(28));
  static const radius32 = BorderRadius.all(Radius.circular(32));
  static const radius48 = BorderRadius.all(Radius.circular(48));

  static const Widget divider = Divider(height: 1, thickness: 0.5);

  /// 顶部状态栏的高度
  static double get statusBarHeight => MediaQuery.of(AppRouter.context).padding.top;

  /// 底部导航条的高度
  static double bottomBarHeightOf(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    return SystemUiBottomInset.resolve(
      mediaQuery.padding.bottom,
      systemBar: mediaQuery.viewPadding.bottom,
      viewSize: mediaQuery.size,
    );
  }

  /// 未开播内容的压暗蒙版：R/G/B 各乘 0.55，保留色相压暗而非去饱和。
  static const ColorFilter offlineDim = ColorFilter.matrix(<double>[
    0.55, 0, 0, 0, 0, //
    0, 0.55, 0, 0, 0, //
    0, 0, 0.55, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);
}
