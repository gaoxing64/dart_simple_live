// 回归测试：桌面端应能用鼠标左键左右拖动切换平台标签（与移动端体验一致）。
//
// Flutter 默认的 ScrollBehavior.dragDevices 只含触摸类指针，鼠标被排除在外，
// 桌面端按住左键拖动不会滚动任何 Scrollable：手机上能左右滑动切换平台标签，
// 桌面上却只能点标签。AppScrollBehavior 把 dragDevices 放开为全部指针设备，
// 由 main.dart 挂在 GetMaterialApp.scrollBehavior 上修复该问题。
//
// 本测试直接使用真实的 IndexedPage / HomePage，仅替换网络数据源。
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart' show TabBarView;
import 'package:simple_live_app/app/app_scroll_behavior.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/home/home_controller.dart';
import 'package:simple_live_app/modules/home/home_list_controller.dart';
import 'package:simple_live_app/modules/indexed/indexed_controller.dart';
import 'package:simple_live_app/modules/indexed/indexed_page.dart';
import 'package:simple_live_app/modules/search/search_list_controller.dart';
import 'package:livecore/livecore.dart';
import 'support/prism_test_app.dart';

/// 假设置：跳过本地存储，保持顶/底栏常驻（首页走 _buildNormal 分支）。
class FakeSettings extends AppSettingsController {
  FakeSettings() {
    siteSort.value = Sites.allSites.keys.toList();
    homeSort.value = Constant.allHomePages.keys.toList();
    hideTopBar.value = false;
    hideBottomBar.value = false;
    barHideType.value = 1;
    navBarStyle.value = 0;
    firstRun = false;
  }

  @override
  // 不读取本地存储（Hive 在 widget test 的 fake-async 环境下不可用）
  // ignore: must_call_super
  Future<void> onInit() async {}
}

/// 假数据源：始终返回满一页数据，不触发翻页，聚焦标签切换本身。
class FakeHomeListController extends HomeListController {
  FakeHomeListController(super.site);

  @override
  Future<List<LiveRoomItem>> getData(int page, int pageSize) async {
    return List.generate(
      pageSize,
      (i) => LiveRoomItem(
        roomId: 'r$page-$i',
        title: 'room $page-$i',
        cover: '',
        userName: 'user $page-$i',
      ),
    );
  }
}

/// 假搜索数据源：返回静态卡片，避免发真实网络请求。
class FakeSearchListController extends SearchListController {
  FakeSearchListController(super.site);

  @override
  Future<List<dynamic>> getData(int page, int pageSize) async {
    if (keyword.isEmpty || page > 1) return [];
    serverHasMore = false;
    return [
      LiveRoomItem(
        roomId: '${site.id}-s1',
        title: 'search ${site.name} $keyword',
        cover: '',
        userName: 'anchor',
      ),
    ];
  }
}

Future<void> pumpHome(
  WidgetTester tester, {
  ScrollBehavior? scrollBehavior,
}) async {
  tester.view.physicalSize = const Size(400 * 3, 800 * 3);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);

  Get.reset();
  Get.put<AppSettingsController>(FakeSettings());
  for (final site in Sites.supportSites) {
    // 先注册，HomeController 初始化时不会覆盖
    Get.put<HomeListController>(FakeHomeListController(site), tag: site.id);
    Get.put<SearchListController>(FakeSearchListController(site), tag: site.id);
  }
  Get.put(IndexedController());

  await tester.pumpWidget(
    wrapPrismTestApp(
      scrollBehavior != null
          ? ScrollConfiguration(behavior: scrollBehavior, child: const IndexedPage())
          : const IndexedPage(),
    ),
  );
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// 以鼠标左键在 [finder] 中心拖动 [dx] / [dy]（负值向左 / 向上），
/// 并等待吸附动画结束（TabController.index 在 ScrollEnd 时才更新）。
Future<void> mouseDrag(
  WidgetTester tester,
  Finder finder,
  double dx, {
  double dy = 0,
}) async {
  final gesture = await tester.startGesture(
    tester.getCenter(finder),
    kind: PointerDeviceKind.mouse,
  );
  const steps = 10;
  for (var i = 0; i < steps; i++) {
    await gesture.moveBy(Offset(dx / steps, dy / steps));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await gesture.up();
  // 页面吸附 + 尾部计时器，避免用例结束时报 pending timer
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// 一个**不经过 EasyRefresh** 的纵向列表。
///
/// 为什么要专门造一个：`EasyRefresh` 会把子树再包一层 `ERScrollBehavior`，
/// 而它的 `dragDevices` 本来也就是全部指针设备——被它包住的
/// [PageGridView] / [PageListView] 在引入 AppScrollBehavior 之前就已经拖得动，
/// 用它当基线测不出任何东西。应用级 scrollBehavior 真正影响的是这类列表
/// （例如直播间的聊天列表）以及 TabBarView / PageView。
Widget verticalListHost(ScrollBehavior? behavior, {ScrollPhysics? physics}) {
  final list = ListView.builder(
    physics: physics,
    itemExtent: 40,
    itemCount: 60,
    itemBuilder: (_, i) => Text('row $i'),
  );
  return wrapPrismTestApp(
    behavior != null ? ScrollConfiguration(behavior: behavior, child: list) : list,
  );
}

ScrollPosition verticalPosition(WidgetTester tester) {
  return tester
      .stateList<ScrollableState>(find.byType(Scrollable))
      .map((state) => state.position)
      .firstWhere((position) => position.axis == Axis.vertical);
}

void main() {
  setUp(() {
    Get.testMode = true;
  });

  test('AppScrollBehavior 放开鼠标等全部指针设备', () {
    const behavior = AppScrollBehavior();
    expect(behavior.dragDevices, contains(PointerDeviceKind.mouse));
    expect(behavior.dragDevices, containsAll(PointerDeviceKind.values));
  });

  testWidgets('默认滚动行为下鼠标左右拖动不会切换平台标签', (tester) async {
    await pumpHome(tester, scrollBehavior: const ScrollBehavior());
    final home = Get.find<HomeController>();
    expect(home.tabController.index, 0);

    await mouseDrag(tester, find.byType(TabBarView), -300);

    expect(
      home.tabController.index,
      0,
      reason: '默认 dragDevices 不含鼠标，这正是桌面端拖不动的根因',
    );
  });

  testWidgets('AppScrollBehavior 下鼠标左右拖动可切换平台标签', (tester) async {
    await pumpHome(tester, scrollBehavior: const AppScrollBehavior());
    final home = Get.find<HomeController>();
    expect(home.tabController.index, 0);

    await mouseDrag(tester, find.byType(TabBarView), -300);
    expect(
      home.tabController.index,
      1,
      reason: '放开鼠标后，向左拖动应切换到下一个平台',
    );

    // 反向拖回应回到第一个平台
    await mouseDrag(tester, find.byType(TabBarView), 300);
    expect(home.tabController.index, 0, reason: '向右拖动应切回上一个平台');
  });

  testWidgets('首页展开搜索结果时也能左右拖动切换平台', (tester) async {
    await pumpHome(tester, scrollBehavior: const AppScrollBehavior());
    final home = Get.find<HomeController>();
    home.openSearch();
    home.searchController.text = '英雄联盟';
    home.submitSearch();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(home.isShowingSearchResults, isTrue);
    expect(home.tabController.index, 0);

    await mouseDrag(tester, find.byType(TabBarView), -300);
    expect(
      home.tabController.index,
      1,
      reason: '首页搜索结果态也应与推荐流一样可以左右拖动切换平台',
    );
  });

  testWidgets('默认滚动行为下鼠标纵向拖动不会滚动列表', (tester) async {
    await tester.pumpWidget(verticalListHost(const ScrollBehavior()));
    await mouseDrag(tester, find.byType(ListView), 0, dy: -200);

    expect(
      verticalPosition(tester).pixels,
      0,
      reason: '默认 dragDevices 不含鼠标，这是桌面端拖不动列表的根因',
    );
  });

  testWidgets('AppScrollBehavior 下鼠标纵向拖动可滚动列表', (tester) async {
    await tester.pumpWidget(verticalListHost(const AppScrollBehavior()));
    await mouseDrag(tester, find.byType(ListView), 0, dy: -200);

    expect(
      verticalPosition(tester).pixels,
      greaterThan(0),
      reason: '放开鼠标后，上下拖动应能滚动列表（与移动端一致）',
    );
  });

  testWidgets('声明了 NeverScrollableScrollPhysics 的列表仍不可拖动', (tester) async {
    await tester.pumpWidget(verticalListHost(
      const AppScrollBehavior(),
      physics: const NeverScrollableScrollPhysics(),
    ));
    await mouseDrag(tester, find.byType(ListView), 0, dy: -200);

    expect(
      verticalPosition(tester).pixels,
      0,
      reason: '放开范围仅限可滚动列表自身，显式禁滚的列表不该被放开',
    );
  });
}
