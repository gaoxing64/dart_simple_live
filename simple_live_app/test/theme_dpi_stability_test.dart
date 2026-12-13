// 回归测试：跨显示器拖拽触发 DPI 变化时，主题对象必须保持结构相等且不触发
// AnimatedTheme 整树插值动画（之前因 WidgetStateProperty.resolveWith 闭包
// 导致 ThemeData != oldThemeData，叠加根节点订阅 MediaQuery 触发 80+ Ticker
// 动画风暴，把 Windows 拖拽主线程卡死 350ms+）。
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';

void main() {
  group('AppStyle 主题结构相等性', () {
    test('相同入参多次 buildTheme 必须相等（浅色 / 深色 / 自定义字体）', () {
      expect(AppStyle.light(), equals(AppStyle.light()));
      expect(AppStyle.darkTheme(), equals(AppStyle.darkTheme()));
      expect(
        AppStyle.darkTheme(fontFamily: 'Microsoft YaHei'),
        equals(AppStyle.darkTheme(fontFamily: 'Microsoft YaHei')),
      );
      expect(
        AppStyle.iconButtonStyle(AppColors.darkColorScheme),
        equals(AppStyle.iconButtonStyle(AppColors.darkColorScheme)),
      );
      expect(
        AppStyle.tonalIconButtonStyle(AppColors.lightColorScheme),
        equals(AppStyle.tonalIconButtonStyle(AppColors.lightColorScheme)),
      );
    });

    test('WidgetStateProperty.fromMap 在各交互态下解析结果与预期一致', () {
      final scheme = AppColors.darkColorScheme;
      final theme = AppStyle.buildTheme(colorScheme: scheme);

      final segBg = theme.segmentedButtonTheme.style!.backgroundColor!;
      expect(segBg.resolve({WidgetState.selected}), scheme.secondaryContainer);
      expect(segBg.resolve(const {}), scheme.surfaceContainerLowest);

      final segFg = theme.segmentedButtonTheme.style!.foregroundColor!;
      expect(segFg.resolve({WidgetState.selected}), scheme.onSecondaryContainer);
      expect(segFg.resolve(const {}), scheme.onSurfaceVariant);

      final navIcon = theme.navigationBarTheme.iconTheme!;
      expect(navIcon.resolve({WidgetState.selected})?.color, scheme.onSecondaryContainer);
      expect(navIcon.resolve(const {})?.color, scheme.onSurfaceVariant);

      final sbThickness = theme.scrollbarTheme.thickness!;
      expect(sbThickness.resolve({WidgetState.hovered}), 6.0);
      expect(sbThickness.resolve({WidgetState.dragged}), 6.0);
      expect(sbThickness.resolve(const {}), 4.0);

      final sbThumb = theme.scrollbarTheme.thumbColor!;
      expect(sbThumb.resolve({WidgetState.dragged}), scheme.onSurfaceVariant.withValues(alpha: 0.6));
      expect(sbThumb.resolve({WidgetState.hovered}), scheme.onSurfaceVariant.withValues(alpha: 0.45));
      expect(sbThumb.resolve(const {}), scheme.onSurfaceVariant.withValues(alpha: 0.25));

      final btnOverlay = AppStyle.iconButtonStyle(scheme).overlayColor!;
      expect(btnOverlay.resolve({WidgetState.pressed}), scheme.onSurfaceVariant.withValues(alpha: 0.1));
      expect(btnOverlay.resolve({WidgetState.focused}), scheme.onSurfaceVariant.withValues(alpha: 0.1));
      expect(btnOverlay.resolve({WidgetState.hovered}), scheme.onSurfaceVariant.withValues(alpha: 0.08));
      expect(btnOverlay.resolve(const {}), isNull);
    });
  });

  testWidgets('父级重建重新调用 AppStyle.buildTheme 或跨屏改 DPI 时不触发 AnimatedTheme 动画', (tester) async {
    tester.view.physicalSize = const Size(2781, 1746);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    late StateSetter triggerRebuild;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          triggerRebuild = setState;
          return MaterialApp(
            theme: AppStyle.light(),
            darkTheme: AppStyle.darkTheme(),
            themeMode: ThemeMode.dark,
            home: const Scaffold(
              body: Center(child: Text('dpi-stability')),
            ),
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(SchedulerBinding.instance.transientCallbackCount, 0);

    // 1. 父级主动重建并重新调用 AppStyle.light()/darkTheme()
    triggerRebuild(() {});
    await tester.pump(const Duration(milliseconds: 16));
    expect(SchedulerBinding.instance.transientCallbackCount, 0);

    // 2. 模拟跨显示器 DPI 变化（2.0 -> 2.5 -> 2.0，逻辑尺寸保持不变）
    tester.view.physicalSize = const Size(3477, 2183);
    tester.view.devicePixelRatio = 2.5;
    await tester.pump(const Duration(milliseconds: 16));
    expect(SchedulerBinding.instance.transientCallbackCount, 0);

    tester.view.physicalSize = const Size(2781, 1746);
    tester.view.devicePixelRatio = 2.0;
    await tester.pump(const Duration(milliseconds: 16));
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
  });
}
