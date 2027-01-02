import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/prism/app_dialogs.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/indexed/indexed_controller.dart';
import 'package:simple_live_app/modules/indexed/indexed_page.dart';
import 'package:simple_live_app/modules/home/home_list_controller.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/live_room_page.dart';
import 'package:simple_live_app/routes/route_path.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/services/window_service.dart';
import 'package:simple_live_app/widgets/collapsible_top_bar_scaffold.dart';
import 'package:simple_live_app/widgets/prism_floating_tab_bar.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/prism_site_tab_bar.dart';
import 'package:simple_live_app/widgets/prism_window_title_bar.dart';
import 'package:simple_live_app/widgets/progressive_fade.dart';

import 'follow_test_harness.dart';
import 'support/prism_test_app.dart';

class _FakeCollapseSource implements TopBarCollapseSource {
  @override
  final RxBool showTopBar = true.obs;

  @override
  final RxDouble barOffset = 0.0.obs;
}

class _StubLiveRoom extends LiveRoomController {
  _StubLiveRoom()
      : super(
          pSite: Sites.allSites[Constant.kDouyu]!,
          pRoomId: 'motion-test',
        );

  @override
  LiveRoomController get focused => this;

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  void onClose() {}
}

void main() {
  setUp(() {
    Get.testMode = true;
    Get.put<LocalStorageService>(FakeLocalStorageService());
    Get.put<AppSettingsController>(FakeSettings(navStyle: 1));
  });

  tearDown(Get.reset);

  testWidgets('CollapsibleTopBarScaffold 不再绘制顶部 ProgressiveFade 遮罩', (tester) async {
    final settings = AppSettingsController.instance;
    settings.hideTopBar.value = true;
    settings.barHideType.value = 1;
    final source = _FakeCollapseSource();

    await tester.pumpWidget(
      wrapPrismTestApp(
        CollapsibleTopBarScaffold(
          appBar: const PrismPageAppBar(title: '首页'),
          body: const Center(child: Text('cards')),
          collapseSource: source,
        ),
        size: const Size(1280, 720),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ProgressiveFade), findsNothing);

    // 模拟顶栏完全收起
    source.barOffset.value = kMaxBarOffset;
    await tester.pumpAndSettle();
    expect(find.byType(ProgressiveFade), findsNothing);
  });

  for (final quality in <LiquidGlassQuality?>[
    null,
    LiquidGlassQuality.standard,
    LiquidGlassQuality.ultra,
  ]) {
    testWidgets('PrismSiteTabBar 在液态玻璃=$quality 下使用无外框 LensGlass 滑块切换平台', (tester) async {
      final controller = TabController(
        length: Sites.supportSites.length,
        vsync: const TestVSync(),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        wrapPrismTestApp(
          SizedBox(
            width: 1280,
            child: PrismSiteTabBar(controller: controller),
          ),
          size: const Size(1280, 100),
          liquidGlass: quality,
          brightness: Brightness.dark,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // 宽屏下所有平台项完整放下，不应出现静态左侧 ShaderMask
      expect(find.byType(ShaderMask), findsNothing);

      final targetSite = Sites.supportSites[2];
      await tester.tap(find.text(targetSite.name));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(controller.index, 2);
    });
  }

  for (final quality in <LiquidGlassQuality?>[
    null,
    LiquidGlassQuality.standard,
    LiquidGlassQuality.ultra,
  ]) {
    testWidgets('LiveRoomPage _ChatTabs 在液态玻璃=$quality 下悬浮叠加于滚动内容之上并双向同步', (tester) async {
      Get.put<FollowService>(FakeFollowService());
      final room = Get.put<LiveRoomController>(_StubLiveRoom());
      room.chatTab.value = 0;

      await tester.pumpWidget(
        wrapPrismTestApp(
          SizedBox(
            width: 360,
            height: 600,
            child: Builder(
              builder: (context) => Column(
                children: [
                  const LiveRoomPage().buildMessageArea(context),
                ],
              ),
            ),
          ),
          size: const Size(360, 600),
          brightness: Brightness.dark,
          liquidGlass: quality,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PrismFloatingTabBar<int>), findsOneWidget);

      final tabBarRect = tester.getRect(find.byType(PrismFloatingTabBar<int>));
      final listRect = tester.getRect(find.byType(ListView).first);
      expect(
        listRect.top,
        lessThanOrEqualTo(tabBarRect.top),
        reason: '滚动列表必须延伸到悬浮四 Tab 胶囊背后以透出玻璃模糊',
      );

      final hasGlassTrack = find
          .descendant(
            of: find.byType(PrismFloatingTabBar<int>),
            matching: find.byType(LiquidGlass),
          )
          .evaluate()
          .isNotEmpty;
      expect(
        hasGlassTrack,
        quality != null,
        reason: quality != null ? '开启液态玻璃时底轨须使用 LiquidGlass' : '关闭液态玻璃时底轨须降级为纯色',
      );

      await tester.tap(find.text('关注'));
      await tester.pumpAndSettle();
      expect(room.chatTab.value, 2);
      expect(tester.takeException(), isNull);
    });
  }

  test('AppRouter.onGenerateRoute 全平台返回 CardPageRoute', () {
    final route = AppRouter.onGenerateRoute(
      const RouteSettings(name: RoutePath.kAppstyleSetting),
    );
    expect(route, isA<CardPageRoute<dynamic>>());
  });

  testWidgets('PrismWindowTitleBar 在 Windows/macOS 与全屏/小窗下显隐正确', (tester) async {
    await tester.pumpWidget(
      wrapPrismTestApp(
        const Column(
          children: [
            PrismWindowTitleBar(forceShow: true, isMacOSOverride: false),
          ],
        ),
        size: const Size(1280, 720),
        brightness: Brightness.dark,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Golive'), findsOneWidget);
    expect(find.bySemanticsLabel('最小化'), findsOneWidget);
    expect(find.bySemanticsLabel('最大化'), findsOneWidget);
    expect(find.bySemanticsLabel('关闭'), findsOneWidget);

    // macOS 隐藏自绘按钮，保留原生红绿灯留白
    await tester.pumpWidget(
      wrapPrismTestApp(
        const Column(
          children: [
            PrismWindowTitleBar(forceShow: true, isMacOSOverride: true),
          ],
        ),
        size: const Size(1280, 720),
        brightness: Brightness.dark,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Golive'), findsOneWidget);
    expect(find.bySemanticsLabel('最小化'), findsNothing);
    expect(find.bySemanticsLabel('关闭'), findsNothing);

    // 自动跟随 WindowService 的全屏 / 小窗状态
    final ws = Get.put<WindowService>(WindowService());
    await tester.pumpWidget(
      wrapPrismTestApp(
        const Column(
          children: [
            PrismWindowTitleBar(isMacOSOverride: false),
          ],
        ),
        size: const Size(1280, 720),
        brightness: Brightness.dark,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Golive'), findsOneWidget);

    ws.isFullScreen.value = true;
    await tester.pumpAndSettle();
    expect(find.text('Golive'), findsNothing);

    ws.isFullScreen.value = false;
    ws.isPIP = true;
    await tester.pumpAndSettle();
    expect(find.text('Golive'), findsNothing);

    ws.isPIP = false;
    await tester.pumpAndSettle();
    expect(find.text('Golive'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets('PrismWindowTitleBar 与 NavigationSidebar 在 $brightness 下同色（chromeSurface）', (tester) async {
      Get.put<FollowService>(FakeFollowService());
      for (final site in Sites.supportSites) {
        Get.put<HomeListController>(FakeHomeListController(site), tag: site.id);
      }
      Get.put<IndexedController>(IndexedController());

      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        wrapPrismTestApp(
          const Column(
            children: [
              PrismWindowTitleBar(forceShow: true, isMacOSOverride: false),
              Expanded(child: IndexedPage()),
            ],
          ),
          size: const Size(1280, 720),
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();

      final scheme = Theme.of(tester.element(find.byType(PrismWindowTitleBar))).colorScheme;
      final titleBox = tester.widget<ColoredBox>(
        find
            .descendant(
              of: find.byType(PrismWindowTitleBar),
              matching: find.byType(ColoredBox),
            )
            .first,
      );
      final sidebarBox = tester.widget<ColoredBox>(
        find
            .ancestor(
              of: find.byType(NavigationSidebar),
              matching: find.byType(ColoredBox),
            )
            .first,
      );

      expect(titleBox.color, scheme.chromeSurface);
      expect(sidebarBox.color, scheme.chromeSurface);
      expect(titleBox.color, sidebarBox.color);
    });
  }

  testWidgets('AppDialogs.showAdaptiveSheet 首行内容不被标题栏遮挡', (tester) async {
    tester.view.physicalSize = const Size(420, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      wrapPrismTestApp(
        Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () {
                AppDialogs.showAdaptiveSheet<void>(
                  context: context,
                  title: 'MiSans',
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    children: const [
                      SizedBox(height: 48, child: Align(alignment: Alignment.centerLeft, child: Text('第一行选项'))),
                      SizedBox(height: 48, child: Align(alignment: Alignment.centerLeft, child: Text('第二行选项'))),
                    ],
                  ),
                );
              },
              child: const Text('打开面板'),
            ),
          ),
        ),
        size: const Size(420, 800),
        brightness: Brightness.dark,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('打开面板'));
    await tester.pumpAndSettle();

    final titleRect = tester.getRect(find.text('MiSans'));
    final firstRowRect = tester.getRect(find.text('第一行选项'));
    expect(firstRowRect.top, greaterThanOrEqualTo(titleRect.bottom));
  });

  testWidgets('PrismSiteTabBar 切换平台不会误滚动外层竖向 PageView', (tester) async {
    final outerPageController = PageController(initialPage: 2);
    final tabController = TabController(
      length: Sites.supportSites.length,
      vsync: const TestVSync(),
    );
    addTearDown(() {
      outerPageController.dispose();
      tabController.dispose();
    });

    await tester.pumpWidget(
      wrapPrismTestApp(
        SizedBox(
          width: 400,
          height: 600,
          child: PageView(
            controller: outerPageController,
            scrollDirection: Axis.vertical,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              const Center(child: Text('home')),
              const Center(child: Text('follow')),
              Column(
                children: [
                  SizedBox(
                    height: 56,
                    child: PrismSiteTabBar(controller: tabController),
                  ),
                  const Expanded(child: Center(child: Text('category'))),
                ],
              ),
            ],
          ),
        ),
        size: const Size(400, 600),
        brightness: Brightness.dark,
      ),
    );
    await tester.pumpAndSettle();
    expect(outerPageController.page, 2.0);

    await tester.tap(find.text(Sites.supportSites.last.name));
    await tester.pumpAndSettle();
    expect(outerPageController.page, 2.0);
  });

  testWidgets('IndexedPage 桌面/移动端切换时侧栏与底栏存在过渡动画且共存于过渡帧', (tester) async {
    Get.put<FollowService>(FakeFollowService());
    for (final site in Sites.supportSites) {
      Get.put<HomeListController>(FakeHomeListController(site), tag: site.id);
    }
    Get.put<IndexedController>(IndexedController());

    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      wrapPrismTestApp(
        const IndexedPage(),
        size: const Size(1280, 720),
        brightness: Brightness.dark,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NavigationSidebar), findsOneWidget);
    expect(find.byType(NavigationDock), findsNothing);

    // 切到移动端竖屏：过渡中途侧栏收拢中、底栏升起中
    tester.view.physicalSize = const Size(420, 900);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(NavigationSidebar), findsOneWidget);
    expect(find.byType(NavigationDock), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byType(NavigationSidebar), findsNothing);
    expect(find.byType(NavigationDock), findsOneWidget);
  });

  testWidgets('AppDialogs.showMapOption 选项圆角与 AlertDialog 底部胶囊按钮对齐', (tester) async {
    await tester.pumpWidget(
      wrapPrismTestApp(
        Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () {
                AppDialogs.showMapOption<int>(
                  const {0: '观看时长', 1: '直播平台'},
                  0,
                  context: context,
                  title: '排序方式',
                );
              },
              child: const Text('打开排序'),
            ),
          ),
        ),
        size: const Size(1280, 720),
        brightness: Brightness.dark,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('打开排序'));
    await tester.pumpAndSettle();

    final cards = tester.widgetList<Card>(find.byType(Card)).toList();
    expect(cards.length, 2);
    for (final card in cards) {
      expect(card.radius, AppCorner.xl);
    }

    final optionRect = tester.getRect(find.byType(Card).first);
    final cancelRect = tester.getRect(find.byType(TextButton));
    expect(optionRect.left, closeTo(cancelRect.left, 0.5));
    expect(optionRect.right, closeTo(cancelRect.right, 0.5));
  });
}
