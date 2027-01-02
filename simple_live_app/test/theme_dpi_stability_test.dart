// Regression test: DPI changes across monitors should not churn theme objects
// or trigger AnimatedTheme rebuild storms under PrismApp.
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';

void main() {
  group('AppTheme 主题结构相等性', () {
    test('相同入参多次 buildThemeData 必须相等（浅色 / 深色 / 自定义字体）', () {
      expect(AppTheme.light(), equals(AppTheme.light()));
      expect(AppTheme.dark(), equals(AppTheme.dark()));
      expect(
        AppTheme.dark(fontFamily: 'Microsoft YaHei'),
        equals(AppTheme.dark(fontFamily: 'Microsoft YaHei')),
      );
      expect(
        AppTheme.light(style: ColorStyle.vivid),
        equals(AppTheme.light(style: ColorStyle.vivid)),
      );
    });
  });

  testWidgets('父级重建重新调用 AppTheme 或跨屏改 DPI 时不触发持续动画', (tester) async {
    tester.view.physicalSize = const Size(2781, 1746);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    late StateSetter triggerRebuild;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          triggerRebuild = setState;
          return PrismApp(
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: ThemeMode.dark,
            liquidGlass: null,
            home: const Surface(
              color: AppPalette.black,
              child: Center(child: Text('dpi-stability')),
            ),
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(SchedulerBinding.instance.transientCallbackCount, 0);

    triggerRebuild(() {});
    await tester.pump(const Duration(milliseconds: 16));
    expect(SchedulerBinding.instance.transientCallbackCount, 0);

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
