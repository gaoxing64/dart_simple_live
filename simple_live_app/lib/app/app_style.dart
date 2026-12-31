import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/system_ui_inset.dart';

class AppColors {
  static ColorScheme lightColorScheme = ColorScheme.fromSeed(
    seedColor: const Color(0xff3498db),
    brightness: Brightness.light,
    dynamicSchemeVariant: DynamicSchemeVariant.expressive,
  );
  static ColorScheme darkColorScheme = ColorScheme.fromSeed(
    seedColor: const Color(0xff3498db),
    brightness: Brightness.dark,
    dynamicSchemeVariant: DynamicSchemeVariant.expressive,
  );

  static const Color black333 = Color(0xFF333333);
}

/// 桌面端即时无过渡切页：Windows / macOS / Linux 点击即开，避免移动端滑入/缩放动效显得拖沓。
class _NoTransitionsBuilder extends PageTransitionsBuilder {
  const _NoTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return child;
  }
}

class AppStyle {
  static ThemeData light({String? fontFamily, ColorScheme? colorScheme}) {
    return buildTheme(
      colorScheme: colorScheme ?? AppColors.lightColorScheme,
      fontFamily: fontFamily,
    );
  }

  static ThemeData darkTheme({String? fontFamily, ColorScheme? colorScheme}) {
    return buildTheme(
      colorScheme: colorScheme ?? AppColors.darkColorScheme,
      fontFamily: fontFamily,
    );
  }

  /// 统一的 Material 3 Expressive 主题构建器（浅色 / 深色共用，彻底避免两套主题漂移）。
  static ThemeData buildTheme({
    required ColorScheme colorScheme,
    String? fontFamily,
  }) {
    final isDark = colorScheme.brightness == Brightness.dark;
    final baseTheme = ThemeData(
      colorScheme: colorScheme,
      useMaterial3: true,
      brightness: colorScheme.brightness,
      fontFamily: fontFamily,
      visualDensity: VisualDensity.standard,
    );

    final expressiveTextTheme = _buildExpressiveTextTheme(
      baseTheme.textTheme,
      colorScheme: colorScheme,
      fontFamily: fontFamily,
    );

    final overlayStyle = (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    );

    return baseTheme.copyWith(
      scaffoldBackgroundColor: colorScheme.surface,
      textTheme: expressiveTextTheme,
      primaryTextTheme: baseTheme.primaryTextTheme.apply(fontFamily: fontFamily),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: ZoomPageTransitionsBuilder(),
          TargetPlatform.windows: _NoTransitionsBuilder(),
          TargetPlatform.macOS: _NoTransitionsBuilder(),
          TargetPlatform.linux: _NoTransitionsBuilder(),
        },
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: colorScheme.primary,
        selectionColor: colorScheme.primary.withValues(alpha: 0.24),
        selectionHandleColor: colorScheme.primary,
      ),
      dividerTheme: DividerThemeData(
        color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        thickness: 1,
        space: 1,
      ),
      // 全局统一列表项大圆角（16dp），hover / 按压高亮同步圆角。
      listTileTheme: ListTileThemeData(
        shape: const RoundedRectangleBorder(borderRadius: M3EShape.radiusLarge),
        iconColor: colorScheme.onSurfaceVariant,
        textColor: colorScheme.onSurface,
        subtitleTextStyle: expressiveTextTheme.bodySmall?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      ),
      // 弹出菜单容器使用 M3 Expressive large 刻度（16dp）。
      popupMenuTheme: PopupMenuThemeData(
        color: colorScheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        shape: const RoundedRectangleBorder(borderRadius: M3EShape.radiusLarge),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colorScheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: M3EShape.radiusExtraLarge),
        titleTextStyle: expressiveTextTheme.headlineSmall?.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: colorScheme.onSurface,
        ),
        contentTextStyle: expressiveTextTheme.bodyMedium?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colorScheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: colorScheme.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        showDragHandle: true,
        dragHandleColor: colorScheme.onSurfaceVariant.withValues(alpha: 0.38),
        dragHandleSize: const Size(36, 4),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(M3EShape.extraLarge)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colorScheme.inverseSurface,
        contentTextStyle: expressiveTextTheme.bodyMedium?.copyWith(
          color: colorScheme.onInverseSurface,
        ),
        shape: const RoundedRectangleBorder(borderRadius: M3EShape.radiusLarge),
        elevation: 3,
      ),
      cardTheme: CardThemeData(
        color: isDark ? colorScheme.surfaceContainerHigh : colorScheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: M3EShape.radiusLarge,
          side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: isDark ? 0.25 : 0.45),
          ),
        ),
      ),
      // M3 Expressive 胶囊按钮体系
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          textStyle: expressiveTextTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          side: BorderSide(color: colorScheme.outlineVariant),
          textStyle: expressiveTextTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          textStyle: expressiveTextTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          shape: const StadiumBorder(),
          backgroundColor: colorScheme.surfaceContainerLow,
          foregroundColor: colorScheme.primary,
          surfaceTintColor: Colors.transparent,
          elevation: 1,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          textStyle: expressiveTextTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(StadiumBorder()),
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
          side: WidgetStatePropertyAll(BorderSide(color: colorScheme.outlineVariant)),
          backgroundColor: WidgetStateProperty.fromMap(<WidgetStatesConstraint, Color>{
            WidgetState.selected: colorScheme.secondaryContainer,
            WidgetState.any: colorScheme.surfaceContainerLowest,
          }),
          foregroundColor: WidgetStateProperty.fromMap(<WidgetStatesConstraint, Color>{
            WidgetState.selected: colorScheme.onSecondaryContainer,
            WidgetState.any: colorScheme.onSurfaceVariant,
          }),
          textStyle: WidgetStatePropertyAll(
            expressiveTextTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: colorScheme.outlineVariant.withValues(alpha: 0.6)),
        backgroundColor: colorScheme.surfaceContainerLow,
        selectedColor: colorScheme.secondaryContainer,
        labelStyle: expressiveTextTheme.labelLarge,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorScheme.surfaceContainerHigh,
        hintStyle: expressiveTextTheme.bodyMedium?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: M3EShape.radiusLarge,
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: M3EShape.radiusLarge,
          borderSide: BorderSide(color: colorScheme.outlineVariant.withValues(alpha: 0.35)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: M3EShape.radiusLarge,
          borderSide: BorderSide(color: colorScheme.primary, width: 1.8),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colorScheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        indicatorColor: colorScheme.secondaryContainer,
        indicatorShape: const StadiumBorder(),
        elevation: 0,
        iconTheme: WidgetStateProperty.fromMap(<WidgetStatesConstraint, IconThemeData>{
          WidgetState.selected: IconThemeData(
            size: 24,
            color: colorScheme.onSecondaryContainer,
          ),
          WidgetState.any: IconThemeData(
            size: 24,
            color: colorScheme.onSurfaceVariant,
          ),
        }),
        labelTextStyle: WidgetStateProperty.fromMap(<WidgetStatesConstraint, TextStyle?>{
          WidgetState.selected: expressiveTextTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: colorScheme.onSurface,
          ),
          WidgetState.any: expressiveTextTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w500,
            color: colorScheme.onSurfaceVariant,
          ),
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: colorScheme.surfaceContainerLow,
        indicatorColor: colorScheme.secondaryContainer,
        indicatorShape: const StadiumBorder(),
        selectedIconTheme: IconThemeData(
          size: 24,
          color: colorScheme.onSecondaryContainer,
        ),
        unselectedIconTheme: IconThemeData(
          size: 24,
          color: colorScheme.onSurfaceVariant,
        ),
        selectedLabelTextStyle: expressiveTextTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: colorScheme.onSurface,
        ),
        unselectedLabelTextStyle: expressiveTextTheme.labelMedium?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: colorScheme.primary,
        inactiveTrackColor: colorScheme.surfaceContainerHighest,
        thumbColor: colorScheme.primary,
        overlayColor: colorScheme.primary.withValues(alpha: 0.14),
        trackHeight: 6,
      ),
      scrollbarTheme: ScrollbarThemeData(
        interactive: true,
        radius: const Radius.circular(M3EShape.full),
        thickness: WidgetStateProperty.fromMap(<WidgetStatesConstraint, double>{
          WidgetState.hovered | WidgetState.dragged: 6,
          WidgetState.any: 4,
        }),
        thumbColor: WidgetStateProperty.fromMap(<WidgetStatesConstraint, Color>{
          WidgetState.dragged: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
          WidgetState.hovered: colorScheme.onSurfaceVariant.withValues(alpha: 0.45),
          WidgetState.any: colorScheme.onSurfaceVariant.withValues(alpha: 0.25),
        }),
      ),
      appBarTheme: AppBarTheme(
        centerTitle: true,
        // 钉住 AppBar 底色为 surface、关闭 scrolledUnderElevation 与 surfaceTint，
        // 避免滚动后与搜索框填充色撞色。
        backgroundColor: colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
          color: colorScheme.onSurface,
        ),
        foregroundColor: colorScheme.onSurface,
        iconTheme: IconThemeData(color: colorScheme.onSurface),
        systemOverlayStyle: overlayStyle,
      ),
    );
  }

  static TextTheme _buildExpressiveTextTheme(
    TextTheme base, {
    required ColorScheme colorScheme,
    String? fontFamily,
  }) {
    final themed = base.apply(
      fontFamily: fontFamily,
      bodyColor: colorScheme.onSurface,
      displayColor: colorScheme.onSurface,
    );
    return themed.copyWith(
      headlineMedium: themed.headlineMedium?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
      headlineSmall: themed.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
      titleLarge: themed.titleLarge?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
      ),
      titleMedium: themed.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
      ),
      titleSmall: themed.titleSmall?.copyWith(
        fontWeight: FontWeight.w600,
      ),
      labelLarge: themed.labelLarge?.copyWith(
        fontWeight: FontWeight.w600,
      ),
      bodySmall: themed.bodySmall?.copyWith(
        color: colorScheme.onSurfaceVariant,
      ),
    );
  }

  /// 圆形图标按钮的统一直径。
  ///
  /// 指的是**高亮 / 水波纹圆的尺寸**，不是点击热区 —— 热区仍由
  /// `MaterialTapTargetSize.padded` 撑到 48dp（视觉 40、热区 48，和 M3 一致）。
  static const double kIconButtonSize = 40;

  /// 宽度驱动网格的列数上限，与首页 [kMaxColumns]（home_list_view.dart）同值。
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

  /// 圆形图标按钮的统一规格：形状、尺寸、hover / 按压 / 聚焦反馈完全一致。
  static ButtonStyle iconButtonStyle(ColorScheme scheme) => ButtonStyle(
        shape: const WidgetStatePropertyAll(CircleBorder()),
        minimumSize: const WidgetStatePropertyAll(
          Size.square(kIconButtonSize),
        ),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        visualDensity: VisualDensity.standard,
        overlayColor: WidgetStateProperty.fromMap(<WidgetStatesConstraint, Color?>{
          WidgetState.pressed | WidgetState.focused: scheme.onSurfaceVariant.withValues(alpha: 0.1),
          WidgetState.hovered: scheme.onSurfaceVariant.withValues(alpha: 0.08),
          WidgetState.any: null,
        }),
      );

  /// 色调圆形图标按钮（用于顶栏主要入口如搜索、刷新，贴合 M3 Expressive Tonal Icon Button）。
  static ButtonStyle tonalIconButtonStyle(ColorScheme scheme) => iconButtonStyle(scheme).copyWith(
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
        foregroundColor: WidgetStatePropertyAll(scheme.onSurface),
      );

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

  static BorderRadius radius4 = BorderRadius.circular(4);
  static BorderRadius radius8 = BorderRadius.circular(8);
  static BorderRadius radius12 = BorderRadius.circular(12);
  static BorderRadius radius16 = BorderRadius.circular(16);
  static BorderRadius radius20 = BorderRadius.circular(20);
  static BorderRadius radius24 = BorderRadius.circular(24);
  static BorderRadius radius28 = BorderRadius.circular(28);
  static BorderRadius radius32 = BorderRadius.circular(32);
  static BorderRadius radius48 = BorderRadius.circular(48);

  /// 顶部状态栏的高度
  static double get statusBarHeight => MediaQuery.of(Get.context!).padding.top;

  /// 底部导航条的高度
  static double bottomBarHeightOf(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    return SystemUiBottomInset.resolve(
      mediaQuery.padding.bottom,
      systemBar: mediaQuery.viewPadding.bottom,
      viewSize: mediaQuery.size,
    );
  }

  /// 全局分割线：不写死 Colors.grey，继承主题 `dividerTheme`（outlineVariant）。
  static Divider get divider => const Divider(
        height: 1,
        thickness: 1,
        indent: 16,
        endIndent: 16,
      );

  /// 未开播内容的压暗蒙版：R/G/B 各乘 0.55，保留色相压暗而非去饱和。
  static const ColorFilter offlineDim = ColorFilter.matrix(<double>[
    0.55, 0, 0, 0, 0, //
    0, 0.55, 0, 0, 0, //
    0, 0, 0.55, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);
}
