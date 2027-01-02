import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/controller/base_controller.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/category/category_list_controller.dart';
import 'package:simple_live_app/modules/category/category_list_view.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/live_room_page.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/widgets/page_grid_view.dart';
import 'package:simple_live_app/widgets/page_list_view.dart';
import 'package:simple_live_app/widgets/status/app_empty_widget.dart';
import 'package:simple_live_app/widgets/status/app_error_widget.dart';
import 'package:simple_live_app/widgets/status/app_loadding_widget.dart';

import 'follow_test_harness.dart';
import 'support/prism_test_app.dart';

class _ControlledPageController extends BasePageController<String> {
  _ControlledPageController({required this.handler});

  final Future<List<String>> Function(int page, int pageSize) handler;

  @override
  Future<List<String>> getData(int page, int pageSize) => handler(page, pageSize);
}

class _ControlledCategoryController extends CategoryListController {
  _ControlledCategoryController({required this.handler}) : super(Sites.allSites[Constant.kDouyu]!);

  final Future<List<AppLiveCategory>> Function() handler;

  @override
  Future<List<AppLiveCategory>> getData(int page, int pageSize) => handler();
}

class _StubLiveRoom extends LiveRoomController {
  _StubLiveRoom()
      : super(
          pSite: Sites.allSites[Constant.kDouyu]!,
          pRoomId: 'loading-state-test',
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

  testWidgets('AppLoaddingWidget 渲染 ActivityIndicator.page 与可选提示文案', (tester) async {
    await tester.pumpWidget(
      wrapPrismTestApp(const AppLoaddingWidget()),
    );
    await tester.pump();
    expect(find.byType(ActivityIndicator), findsOneWidget);
    expect(find.text('正在加载…'), findsOneWidget);

    await tester.pumpWidget(
      wrapPrismTestApp(const AppLoaddingWidget(label: null)),
    );
    await tester.pump();
    expect(find.byType(ActivityIndicator), findsOneWidget);
    expect(find.text('正在加载…'), findsNothing);
  });

  testWidgets('PageGridView 覆盖首屏加载、成功展示、空状态与错误状态', (tester) async {
    final gate = Completer<List<String>>();
    final controller = _ControlledPageController(
      handler: (page, __) => page == 1 ? gate.future : Future.value(const []),
    );

    await tester.pumpWidget(
      wrapPrismTestApp(
        PageGridView(
          pageController: controller,
          firstRefresh: true,
          crossAxisCount: 2,
          itemBuilder: (_, i) => Text(controller.list[i]),
        ),
      ),
    );
    // 首帧即显示等待态（无白屏闪烁）
    expect(find.text('正在加载…'), findsOneWidget);
    await tester.pump();
    expect(find.text('正在加载…'), findsOneWidget);

    // 返回数据后隐藏等待态
    gate.complete(['房间 A', '房间 B']);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('正在加载…'), findsNothing);
    expect(find.text('房间 A'), findsOneWidget);

    // 模拟空态
    controller.list.clear();
    controller.pageEmpty.value = true;
    await tester.pump();
    expect(find.byType(AppEmptyWidget), findsOneWidget);
    expect(find.text('正在加载…'), findsNothing);

    // 模拟错误态
    controller.pageEmpty.value = false;
    controller.pageError.value = true;
    controller.errorMsg.value = '网络超时';
    await tester.pump();
    expect(find.byType(AppErrorWidget), findsOneWidget);
    expect(find.text('网络超时'), findsOneWidget);
  });

  testWidgets('PageListView 默认在首次加载期间显示居中等待动效', (tester) async {
    final gate = Completer<List<String>>();
    final controller = _ControlledPageController(
      handler: (page, __) => page == 1 ? gate.future : Future.value(const []),
    );

    await tester.pumpWidget(
      wrapPrismTestApp(
        PageListView(
          pageController: controller,
          firstRefresh: true,
          itemBuilder: (_, i) => Text(controller.list[i]),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('正在加载…'), findsOneWidget);

    gate.complete(['条目 1']);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('正在加载…'), findsNothing);
    expect(find.text('条目 1'), findsOneWidget);
  });

  testWidgets('CategoryListView 覆盖加载中、空态与错误态', (tester) async {
    final gate = Completer<List<AppLiveCategory>>();
    final controller = Get.put<CategoryListController>(
      _ControlledCategoryController(handler: () => gate.future),
      tag: Constant.kDouyu,
    );

    await tester.pumpWidget(
      wrapPrismTestApp(const CategoryListView(Constant.kDouyu)),
    );
    await tester.pump();
    expect(find.text('正在加载分类…'), findsOneWidget);

    gate.complete([]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.pageEmpty.value, isTrue);
    expect(find.text('正在加载分类…'), findsNothing);
    expect(find.byType(AppEmptyWidget), findsOneWidget);

    controller.pageEmpty.value = false;
    controller.pageError.value = true;
    controller.errorMsg.value = '分类加载失败';
    await tester.pump();
    expect(find.byType(AppErrorWidget), findsOneWidget);
    expect(find.text('分类加载失败'), findsOneWidget);
  });

  testWidgets('LiveRoomPage.buildFollowList 冷启动空列表刷新时显示 AppLoaddingWidget', (tester) async {
    final follow = Get.put<FollowService>(FakeFollowService());
    follow.liveList.clear();
    follow.updating.value = true;
    Get.put<LiveRoomController>(_StubLiveRoom());

    await tester.pumpWidget(
      wrapPrismTestApp(
        Builder(
          builder: (context) => SizedBox(
            width: 360,
            height: 600,
            child: const LiveRoomPage().buildFollowList(),
          ),
        ),
        size: const Size(360, 600),
      ),
    );
    await tester.pump();
    expect(find.byType(AppLoaddingWidget), findsOneWidget);
    expect(find.text('正在刷新关注…'), findsOneWidget);
  });
}
