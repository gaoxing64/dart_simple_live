import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:livecore/livecore.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/models/layout/live_room_panel_layout.dart';
import 'package:simple_live_app/modules/indexed/indexed_controller.dart';
import 'package:simple_live_app/modules/indexed/indexed_page.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/live_room_page.dart';
import 'package:simple_live_app/modules/mine/mine_page.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/services/proxy/proxy_service.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/home/home_list_controller.dart';

import 'follow_test_harness.dart';
import 'support/prism_test_app.dart';

void main() {
  setUp(() {
    Get.testMode = true;
    Utils.packageInfo = PackageInfo(
      appName: 'Golive',
      packageName: 'golive',
      version: '2.0.4',
      buildNumber: '20004',
    );
  });

  tearDown(() {
    AppOverlay.resetForTest();
    Get.reset();
  });

  testWidgets('MinePage renders without error on narrow portrait viewport', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      wrapPrismTestApp(
        const MinePage(),
        size: const Size(420, 900),
        brightness: Brightness.dark,
        liquidGlass: LiquidGlassQuality.standard,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Golive'), findsOneWidget);
  });

  testWidgets('MinePage renders without error with ProxyService in dark mode', (tester) async {
    Get.put<ProxyService>(ProxyService());
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      wrapPrismTestApp(
        const MinePage(),
        size: const Size(420, 900),
        brightness: Brightness.dark,
        liquidGlass: LiquidGlassQuality.standard,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('网络代理'), findsOneWidget);
  });

  testWidgets('MinePage renders without error on wide landscape viewport', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      wrapPrismTestApp(
        const MinePage(),
        size: const Size(1280, 720),
        brightness: Brightness.dark,
        liquidGlass: LiquidGlassQuality.ultra,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Golive'), findsOneWidget);
  });

  testWidgets('IndexedPage switches to MinePage with LiquidGlass standard and resizes', (tester) async {
    Get.put<LocalStorageService>(FakeLocalStorageService());
    final settings = Get.put<AppSettingsController>(FakeSettings(navStyle: 1));
    settings.hideBottomBar.value = false;
    Get.put<FollowService>(FakeFollowService());
    Get.put<ProxyService>(ProxyService());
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
        liquidGlass: LiquidGlassQuality.standard,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Resize to narrow portrait like Screenshot 1
    tester.view.physicalSize = const Size(420, 900);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Tap "我的" tab on NavigationDock
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Golive'), findsOneWidget);

    // Switch to 关注 and 分类 and back to 我的
    await tester.tap(find.text('关注'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'FollowUserPage');

    await tester.tap(find.text('分类'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'CategoryPage');

    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'MinePage second visit');

    await tester.tap(find.text('首页'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'HomePage return');
  });

  testWidgets('IndexedPage switches tabs with LiquidGlass ultra and off', (tester) async {
    Get.put<LocalStorageService>(FakeLocalStorageService());
    final settings = Get.put<AppSettingsController>(FakeSettings(navStyle: 1));
    settings.hideBottomBar.value = false;
    Get.put<FollowService>(FakeFollowService());
    Get.put<ProxyService>(ProxyService());
    for (final site in Sites.supportSites) {
      Get.put<HomeListController>(FakeHomeListController(site), tag: site.id);
    }
    final indexed = Get.put<IndexedController>(IndexedController());

    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    for (final quality in <LiquidGlassQuality?>[
      LiquidGlassQuality.standard,
      LiquidGlassQuality.ultra,
      null,
    ]) {
      await tester.pumpWidget(
        wrapPrismTestApp(
          const IndexedPage(),
          size: const Size(420, 900),
          brightness: Brightness.dark,
          liquidGlass: quality,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'initial quality=$quality');

      indexed.setIndex(3);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'mine quality=$quality');
      expect(find.text('Golive'), findsOneWidget);
    }
  });

  for (final quality in <LiquidGlassQuality?>[
    null,
    LiquidGlassQuality.standard,
    LiquidGlassQuality.ultra,
  ]) {
    testWidgets('Right panel stays constrained to resolved panelWidth (quality=$quality)', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        wrapPrismTestApp(
          const Center(child: Text('video-area')),
          size: const Size(1280, 720),
          brightness: Brightness.dark,
          liquidGlass: quality,
        ),
      );
      await tester.pumpAndSettle();

      AppOverlay.showRightPanel(
        title: '更多',
        width: 320,
        matchWidth: 360,
        child: const Center(child: Text('panel-content')),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final expectedWidth = resolveRightPanelWidth(
        preferredWidth: 320,
        viewportWidth: 1280,
        matchWidth: 360,
      );
      final headerRect = tester.getRect(find.text('更多'));
      expect(headerRect.left, greaterThan(1280 - expectedWidth - 1));
      expect(headerRect.right, lessThanOrEqualTo(1280));
      // 外部遮罩应立即拦截指针（pointerDown 即时收起），不误触下层播放器。
      expect(find.byKey(const ValueKey('right-panel-dismiss-barrier')).hitTestable(), findsOneWidget);
      await tester.tapAt(const Offset(100, 360));
      await tester.pumpAndSettle();
      expect(find.text('video-area').hitTestable(), findsOneWidget);
    });
  }

  testWidgets('Chat message bubbles shrink-wrap to content width', (tester) async {
    Get.put<LocalStorageService>(FakeLocalStorageService());
    Get.put<AppSettingsController>(FakeSettings(navStyle: 1));
    final room = Get.put<LiveRoomController>(_StubLiveRoom());

    final shortMsg = LiveMessage(
      type: LiveMessageType.chat,
      userName: '甲',
      message: '好',
      color: LiveMessageColor.white,
    );
    final longMsg = LiveMessage(
      type: LiveMessageType.chat,
      userName: '夜夜笙歌8012',
      message: '五分钟稳定被单杀谁不怕',
      color: LiveMessageColor.white,
    );

    await tester.pumpWidget(
      wrapPrismTestApp(
        SizedBox(
          width: 360,
          child: Builder(
            builder: (context) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const LiveRoomPage().buildMessageItem(shortMsg, context),
                const SizedBox(height: 8),
                const LiveRoomPage().buildMessageItem(longMsg, context),
              ],
            ),
          ),
        ),
        size: const Size(360, 600),
        brightness: Brightness.dark,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final shortContainer = tester.getRect(
      find.ancestor(of: find.textContaining('甲：好'), matching: find.byType(Container)).first,
    );
    final longContainer = tester.getRect(
      find.ancestor(of: find.textContaining('五分钟稳定被单杀谁不怕'), matching: find.byType(Container)).first,
    );

    expect(shortContainer.width, lessThan(longContainer.width));
    expect(shortContainer.width, lessThan(180));
    expect(longContainer.width, lessThanOrEqualTo(360));
    expect(room.messages, isEmpty);
  });
}

class _StubLiveRoom extends LiveRoomController {
  _StubLiveRoom()
      : super(
          pSite: Sites.allSites[Constant.kDouyu]!,
          pRoomId: 'bubble-width-test',
        );

  @override
  LiveRoomController get focused => this;

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  void onClose() {}
}
