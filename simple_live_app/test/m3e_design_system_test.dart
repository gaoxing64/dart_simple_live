import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/models/font_model.dart';
import 'package:simple_live_app/modules/mine/mine_page.dart';
import 'package:simple_live_app/modules/settings/appstyle_settings/appstyle_setting_controller.dart';
import 'package:simple_live_app/modules/settings/appstyle_settings/appstyle_setting_page.dart';
import 'package:simple_live_app/widgets/expressive_site_tab_bar.dart';
import 'package:simple_live_app/widgets/filter_button.dart';
import 'package:simple_live_app/widgets/settings/m3e_segmented_group.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';
import 'package:simple_live_app/widgets/top_progressive_fade.dart';

class _FakeSettings extends AppSettingsController {
  @override
  // ignore: must_call_super
  Future<void> onInit() async {}

  @override
  void setThemeMode(int e) {
    themeMode.value = AppSettingsController.normalizeThemeModeIndex(e);
  }
}

class _FakeStyleController extends AppStyleSettingController {
  _FakeStyleController() {
    final font = FontModel(id: 'default', name: '默认字体', files: const [], desc: '', official: '');
    curFontModel.value = font;
    fontMap[font] = font.name;
  }

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  void setTheme(int index) {
    Get.find<AppSettingsController>().setThemeMode(index);
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('zh_CN');
    Utils.packageInfo = PackageInfo(
      appName: 'Golive',
      packageName: 'com.golive.app',
      version: '1.9.2',
      buildNumber: '10902',
    );
  });

  setUp(() {
    Get.testMode = true;
    Get.put<AppSettingsController>(_FakeSettings());
  });

  tearDown(Get.reset);

  group('M3E 令牌与 UI Essentials 扩展', () {
    test('M3EShape.segmentedRadius 覆盖单项、首项、中间项、末项', () {
      expect(M3EShape.segmentedRadius(0, 1), M3EShape.radiusLargeIncreased);
      expect(
        M3EShape.segmentedRadius(0, 3),
        const BorderRadius.vertical(
          top: Radius.circular(M3EShape.largeIncreased),
          bottom: Radius.circular(M3EShape.extraSmall),
        ),
      );
      expect(M3EShape.segmentedRadius(1, 3), M3EShape.radiusExtraSmall);
      expect(
        M3EShape.segmentedRadius(2, 3),
        const BorderRadius.vertical(
          top: Radius.circular(M3EShape.extraSmall),
          bottom: Radius.circular(M3EShape.largeIncreased),
        ),
      );
    });

    test('StringX 拦截 null、空串与字面 null', () {
      const String? missing = null;
      expect(missing.isUsable, isFalse);
      expect(missing.orPlaceholder(), '-');
      expect(''.orPlaceholder('暂无'), '暂无');
      expect('  '.orPlaceholder(), '-');
      expect('null'.orPlaceholder(), '-');
      expect('主播A'.orPlaceholder(), '主播A');
    });

    test('DateTimeX 与 NumX 本地化格式化', () {
      final now = DateTime.now();
      expect(now.formattedDayOrDate(), startsWith('今天 '));
      expect(now.subtract(const Duration(days: 1)).formattedDayOrDate(), startsWith('昨天 '));
      const DateTime? nullDate = null;
      expect(nullDate.formattedDate(), '-');
      expect(1234567.humanizedCount(locale: 'en_US'), '1,234,567');
    });
  });

  group('AppStyle Material 3 Expressive 主题', () {
    test('浅色与深色主题包含完整的 M3E 组件主题与桌面端无过渡配置', () {
      for (final theme in [AppStyle.light(), AppStyle.darkTheme()]) {
        expect(theme.useMaterial3, isTrue);
        expect(theme.textSelectionTheme.cursorColor, theme.colorScheme.primary);
        expect(theme.pageTransitionsTheme.builders[TargetPlatform.windows], isNotNull);
        expect(theme.pageTransitionsTheme.builders[TargetPlatform.macOS], isNotNull);
        expect(theme.pageTransitionsTheme.builders[TargetPlatform.linux], isNotNull);
        expect(
          theme.dialogTheme.shape,
          const RoundedRectangleBorder(borderRadius: M3EShape.radiusExtraLarge),
        );
        expect(
          theme.popupMenuTheme.shape,
          const RoundedRectangleBorder(borderRadius: M3EShape.radiusLarge),
        );
      }
    });
  });

  group('核心 M3E 页面与组件渲染', () {
    testWidgets('MinePage 在浅色与深色 M3E 主题下无溢出渲染并展示版本号', (tester) async {
      for (final theme in [AppStyle.light(), AppStyle.darkTheme()]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: const Scaffold(body: MinePage()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Golive'), findsOneWidget);
        expect(find.text('v1.9.2 (10902)'), findsWidgets);
        expect(find.text('观看记录'), findsOneWidget);
        expect(find.text('偏好设置'), findsOneWidget);
      }
    });

    testWidgets('AppStyleSettingPage 使用 SegmentedButton 切换深浅色主题', (tester) async {
      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Get.put<AppStyleSettingController>(_FakeStyleController());
      await tester.pumpWidget(
        MaterialApp(
          theme: AppStyle.light(),
          home: const AppStyleSettingPage(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SegmentedButton<int>), findsOneWidget);
      await tester.tap(find.text('深色模式'));
      await tester.pumpAndSettle();
      expect(Get.find<AppSettingsController>().themeModeIndex, 2);

      // 8 个预设主题色圆片，每个包含上/左下/右下 3 块 ColoredBox，均须具非零尺寸。
      final swatchBoxes = find.descendant(
        of: find.byType(ClipOval),
        matching: find.byType(ColoredBox),
      );
      expect(swatchBoxes, findsNWidgets(24));
      for (final element in swatchBoxes.evaluate()) {
        final size = (element.renderObject as RenderBox).size;
        expect(size.width, greaterThan(0));
        expect(size.height, greaterThan(0));
      }
    });

    testWidgets('MinePage 快捷网格不继承 MediaQuery 顶部/底部留白', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppStyle.darkTheme(),
          home: const MediaQuery(
            data: MediaQueryData(
              size: Size(390, 844),
              padding: EdgeInsets.only(top: 32, bottom: 96),
            ),
            child: Scaffold(body: MinePage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gridHeight = tester.getSize(find.byType(GridView)).height;
      // 2 行 * 68 + 10 行间距 = 146；若未清零 padding 会额外叠加 top(32)+bottom(96)=128。
      expect(gridHeight, lessThanOrEqualTo(150));

      final syncCardBottom =
          tester.getBottomLeft(find.ancestor(of: find.text('数据同步'), matching: find.byType(Material)).first).dy;
      final sectionTop = tester.getTopLeft(find.text('偏好设置')).dy;
      expect(sectionTop - syncCardBottom, lessThan(40));
    });

    testWidgets('FilterButton 与 SettingsCard 在选中/未选中态正常渲染', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppStyle.light(),
          home: Scaffold(
            body: SettingsCard(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    FilterButton(text: '游戏', selected: true, onTap: () => tapped = true),
                    const SizedBox(width: 8),
                    const FilterButton(text: '音乐', selected: false),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      await tester.tap(find.text('游戏'));
      expect(tapped, isTrue);
    });

    testWidgets('ExpressiveSiteTabBar 正常渲染所有平台标签', (tester) async {
      final sampleSites = Sites.allSites.values.take(4).toList();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppStyle.light(),
          home: DefaultTabController(
            length: sampleSites.length,
            child: Builder(
              builder: (context) => Scaffold(
                appBar: AppBar(
                  title: ExpressiveSiteTabBar(
                    controller: DefaultTabController.of(context),
                    sites: sampleSites,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ExpressiveSiteTabBar), findsOneWidget);
      expect(find.text(sampleSites.first.name), findsOneWidget);
    });

    testWidgets('M3ESegmentedGroup 按首/中/末位置分配分段圆角并保持独立瓦片', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppStyle.light(),
          home: const Scaffold(
            body: M3ESegmentedGroup(
              children: [
                ListTile(title: Text('第一项')),
                ListTile(title: Text('第二项')),
                ListTile(title: Text('第三项')),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final shapes = tester
          .widgetList<Material>(
            find.descendant(
              of: find.byType(M3ESegmentedGroup),
              matching: find.byType(Material),
            ),
          )
          .map((m) => m.shape)
          .whereType<RoundedRectangleBorder>()
          .toList();
      expect(shapes.length, 3);
      expect(shapes[0].borderRadius, M3EShape.segmentedRadius(0, 3));
      expect(shapes[1].borderRadius, M3EShape.segmentedRadius(1, 3));
      expect(shapes[2].borderRadius, M3EShape.segmentedRadius(2, 3));
    });

    testWidgets('TopProgressiveFade 在无顶部安全区时零开销透传，有安全区时启用 ShaderMask', (tester) async {
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(padding: EdgeInsets.zero),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: TopProgressiveFade(child: Text('desktop')),
          ),
        ),
      );
      expect(find.byType(ShaderMask), findsNothing);
      expect(find.text('desktop'), findsOneWidget);

      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(padding: EdgeInsets.only(top: 44)),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: TopProgressiveFade(child: Text('mobile')),
          ),
        ),
      );
      expect(find.byType(ShaderMask), findsOneWidget);
      expect(find.text('mobile'), findsOneWidget);
    });
  });
}
