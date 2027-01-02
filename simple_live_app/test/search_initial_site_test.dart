// 首页页内展开搜索（PrismExpandingSearchBar + 紧凑纯 Logo 平台切签）回归测试。
//
// 锁住核心交互契约：
//   1. 首页顶栏不再跳独立 SearchPage，点 🔍 原位展开 Prism 液态融合搜索胶囊；
//   2. 宽屏展开时平台 Tab 收为纯 Logo 胶囊同排展示；窄屏展开时顶栏满宽、下方滑出紧凑纯 Logo 条；
//   3. 支持「先搜词、再切平台」：按回车提交后，切换平台 Logo 自动在新平台上触发检索；
//   4. 内置 clearField（「清除搜索」）一键清词并返回推荐流，但保持搜索框展开与焦点；
//   5. 「房间 / 主播」模式切换胶囊可切换搜索类型并刷新当前平台；
//   6. 点击 ✕ 或系统返回（Utils.appBack）收起搜索并清词，切走 Tab 后不再拦截返回。
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/modules/home/home_controller.dart';
import 'package:simple_live_app/modules/home/home_list_controller.dart';
import 'package:simple_live_app/modules/indexed/indexed_controller.dart';
import 'package:simple_live_app/modules/indexed/indexed_page.dart';
import 'package:simple_live_app/modules/search/search_list_controller.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/widgets/prism_site_tab_bar.dart';

import 'follow_test_harness.dart';
import 'support/prism_test_app.dart';

class _FakeSearchListController extends SearchListController {
  _FakeSearchListController(super.site);

  final List<(String keyword, int mode)> queries = [];

  @override
  Future<List<dynamic>> getData(int page, int pageSize) async {
    if (keyword.isEmpty || page > 1) {
      return [];
    }
    queries.add((keyword, searchMode.value));
    serverHasMore = false;
    if (searchMode.value == 1) {
      return [
        LiveAnchorItem(
          roomId: '${site.id}-anchor-1',
          avatar: '',
          userName: '${site.name}-主播-$keyword',
          liveStatus: true,
        ),
      ];
    }
    return [
      LiveRoomItem(
        roomId: '${site.id}-room-1',
        title: '${site.name}-结果-$keyword',
        cover: '',
        userName: '${site.name}-播主',
      ),
    ];
  }
}

Future<Map<String, _FakeSearchListController>> _pumpHome(
  WidgetTester tester, {
  required Size size,
  LiquidGlassQuality? liquidGlass = LiquidGlassQuality.standard,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  Get.reset();
  Get.put<LocalStorageService>(FakeLocalStorageService());
  Get.put<AppSettingsController>(FakeSettings(navStyle: 1));
  Get.put<FollowService>(FakeFollowService());

  final searchControllers = <String, _FakeSearchListController>{};
  for (final site in Sites.supportSites) {
    Get.put<HomeListController>(FakeHomeListController(site), tag: site.id);
    final fakeSearch = _FakeSearchListController(site);
    searchControllers[site.id] = fakeSearch;
    Get.put<SearchListController>(fakeSearch, tag: site.id);
  }
  Get.put<IndexedController>(IndexedController());

  await tester.pumpWidget(
    wrapPrismTestApp(
      const IndexedPage(),
      size: size,
      liquidGlass: liquidGlass,
      brightness: Brightness.dark,
    ),
  );
  await settle(tester);
  return searchControllers;
}

void main() {
  setUp(() {
    Get.testMode = true;
  });

  tearDown(Get.reset);

  group('首页 tab -> 平台 id 映射', () {
    test('按 Sites.supportSites 顺序精确映射并保护越界', () {
      Get.put<LocalStorageService>(FakeLocalStorageService());
      Get.put<AppSettingsController>(FakeSettings(navStyle: 1));
      for (var i = 0; i < Sites.supportSites.length; i++) {
        expect(siteIdAtHomeTab(i), Sites.supportSites[i].id);
      }
      expect(siteIdAtHomeTab(-1), isNull);
      expect(siteIdAtHomeTab(Sites.supportSites.length), isNull);
    });
  });

  testWidgets('宽屏首页：展开搜索后平台 Tab 切为纯 Logo 紧凑态，支持先搜词再切平台、一键清词与模式切换', (tester) async {
    final searchMap = await _pumpHome(tester, size: const Size(1280, 720));
    final home = Get.find<HomeController>();
    final firstSite = Sites.supportSites[0];
    final huyaIndex = Sites.supportSites.indexWhere((s) => s.id == Constant.kHuya);
    final huyaSite = Sites.supportSites[huyaIndex];

    // 折叠态：有 🔍 按钮，无 SearchField，顶栏非紧凑态
    expect(find.byTooltip('搜索'), findsOneWidget);
    expect(find.byType(SearchField), findsNothing);
    expect(
      tester.widget<PrismSiteTabBar>(find.byKey(const ValueKey('home-site-tab-bar'))).compact,
      isFalse,
    );

    // 展开搜索
    await tester.tap(find.byTooltip('搜索'));
    await settle(tester);

    expect(home.searchExpanded.value, isTrue);
    expect(find.byKey(const Key('home-search-field')), findsOneWidget);
    expect(find.byType(SearchField), findsOneWidget);
    expect(find.byTooltip('收起搜索'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isTrue);
    expect(
      tester.widget<PrismSiteTabBar>(find.byKey(const ValueKey('home-site-tab-bar'))).compact,
      isTrue,
    );
    // 宽屏不需要下方额外紧凑平台条
    expect(find.byKey(const ValueKey('home-compact-site-bar')), findsNothing);

    // 输入但不回车：不主动发远端请求（确认 3A：按回车提交）
    await tester.enterText(find.byKey(const Key('home-search-field')), '英雄联盟');
    await settle(tester);
    expect(searchMap[firstSite.id]!.queries, isEmpty);

    // 按回车提交：在当前平台检索
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await settle(tester);
    expect(home.searchQuery.value, '英雄联盟');
    expect(searchMap[firstSite.id]!.queries, [('英雄联盟', 0)]);
    expect(searchMap[huyaSite.id]!.queries, isEmpty);
    expect(find.text('${firstSite.name}-结果-英雄联盟'), findsOneWidget);

    // 先搜词、再切平台：点击虎牙纯 Logo 胶囊
    await tester.tap(find.bySemanticsLabel(huyaSite.name));
    await settle(tester);
    expect(home.tabController.index, huyaIndex);
    expect(searchMap[huyaSite.id]!.queries, [('英雄联盟', 0)]);
    expect(find.text('${huyaSite.name}-结果-英雄联盟'), findsOneWidget);

    // 切换「房间 / 主播」模式为「主播」并刷新当前平台
    // PopupAnchor 回落动画 500ms 结束后才在 completed.whenComplete 中触发 onPressed。
    await tester.tap(find.byKey(const Key('home-search-mode-button')));
    await settle(tester);
    await tester.tap(find.text('主播'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(home.searchMode.value, 1);
    expect(searchMap[huyaSite.id]!.queries.last, ('英雄联盟', 1));
    expect(find.text('${huyaSite.name}-主播-英雄联盟'), findsOneWidget);

    // 点击 SearchField 内置一键清除按钮：清空输入与结果，但保持搜索框展开与焦点
    await tester.tap(find.byTooltip('清除搜索'));
    await settle(tester);
    expect(home.searchExpanded.value, isTrue);
    expect(home.searchController.text, isEmpty);
    expect(home.searchQuery.value, isEmpty);
    expect(home.isShowingSearchResults, isFalse);
    expect(find.byType(SearchField), findsOneWidget);
    expect(tester.testTextInput.isVisible, isTrue);

    // 点击右侧圆形 ✕ 收起搜索并恢复完整平台名称
    await tester.tap(find.byTooltip('收起搜索'));
    await settle(tester);
    expect(home.searchExpanded.value, isFalse);
    expect(find.byType(SearchField), findsNothing);
    expect(
      tester.widget<PrismSiteTabBar>(find.byKey(const ValueKey('home-site-tab-bar'))).compact,
      isFalse,
    );
    expect(tester.takeException(), isNull);
    await settleEnd(tester);
  });

  testWidgets('窄屏首页：展开搜索时顶栏满宽、下方滑出紧凑纯 Logo 条且支持切平台搜索', (tester) async {
    final searchMap = await _pumpHome(
      tester,
      size: const Size(400, 800),
      liquidGlass: null,
    );
    final home = Get.find<HomeController>();
    final secondSite = Sites.supportSites[1];

    // 折叠态点击平台标签不受叠层搜索栏阻挡
    await tester.tap(find.text(secondSite.name));
    await settle(tester);
    expect(home.tabController.index, 1);

    // 展开搜索：出现下方紧凑纯 Logo 条
    await tester.tap(find.byTooltip('搜索'));
    await settle(tester);
    expect(find.byKey(const ValueKey('home-compact-site-bar')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('home-search-field')), 'DOTA2');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await settle(tester);
    expect(searchMap[secondSite.id]!.queries, [('DOTA2', 0)]);

    // 在下方紧凑纯 Logo 条点击第 0 个平台
    final firstSite = Sites.supportSites[0];
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('home-compact-site-bar')),
        matching: find.bySemanticsLabel(firstSite.name),
      ),
    );
    await settle(tester);
    expect(home.tabController.index, 0);
    expect(searchMap[firstSite.id]!.queries, [('DOTA2', 0)]);

    // 返回键（Utils.appBack）先收起搜索
    Utils.appBack();
    await settle(tester);
    expect(home.searchExpanded.value, isFalse);
    expect(find.byKey(const ValueKey('home-compact-site-bar')), findsNothing);
    expect(tester.takeException(), isNull);
    await settleEnd(tester);
  });

  testWidgets('切到其他 Tab 后首页不再拦截返回', (tester) async {
    await _pumpHome(tester, size: const Size(1280, 720));
    final home = Get.find<HomeController>();

    await tester.tap(find.byTooltip('搜索'));
    await settle(tester);
    expect(home.searchExpanded.value, isTrue);

    Get.find<IndexedController>().setIndex(1);
    await settle(tester);
    expect(home.isPageActive.value, isFalse);
    final scope = tester.widget<PopScope>(
      find.byKey(const ValueKey('home-back-scope'), skipOffstage: false),
    );
    expect(scope.canPop, isTrue);
    await settleEnd(tester);
  });
}
