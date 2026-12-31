import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/live_room_page.dart';
import 'package:simple_live_app/models/layout/sidebar_layout.dart';
import 'package:simple_live_app/modules/settings/appstyle_settings/appstyle_setting_controller.dart';
import 'package:livecore/livecore.dart';

class _FakeSettings extends AppSettingsController {
  @override
  // ignore: must_call_super
  Future<void> onInit() async {}
}

class _FakeRoom extends LiveRoomController {
  _FakeRoom()
      : super(
          pSite: Sites.allSites.values.first,
          pRoomId: 'chat-tab-test',
        );

  @override
  LiveRoomController get focused => this;

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  void onClose() {}
}

/// 只验证横屏骨架的几何：把视频区与侧栏换成两块纯色，
/// 避开 `PlayerShortcuts` / 真播放器这些单测环境跑不动的东西。
/// 带 key 是为了在满屏别的 `ColoredBox` 里精确取到这两块。
class _LayoutProbePage extends LiveRoomPage {
  const _LayoutProbePage();

  static const videoKey = ValueKey('probe-video');
  static const chatKey = ValueKey('probe-chat');

  @override
  Widget buildLiveRoomVideoArea() => const ColoredBox(
        key: videoKey,
        color: Color(0xFF00FF00),
      );

  @override
  Widget buildChatColumn(BuildContext context) => const ColoredBox(
        key: chatKey,
        color: Color(0xFF0000FF),
      );
}

void main() {
  group('侧栏宽度夹取', () {
    test('窗口足够宽时原样返回期望值', () {
      expect(
        resolveLiveRoomSidebarWidth(desired: 360, availableWidth: 1200),
        360,
      );
    });

    test('低于下限按下限处理', () {
      expect(
        resolveLiveRoomSidebarWidth(desired: 100, availableWidth: 1200),
        kLiveRoomSidebarMinWidth,
      );
    });

    test('高于上限按上限处理', () {
      expect(
        resolveLiveRoomSidebarWidth(desired: 900, availableWidth: 1600),
        kLiveRoomSidebarMaxWidth,
      );
    });

    test('窗口不够宽时优先给视频区留够宽度', () {
      // 820 - 320 = 500，小于侧栏上限 560，侧栏让到 500。
      expect(
        resolveLiveRoomSidebarWidth(desired: 560, availableWidth: 820),
        500,
      );
    });

    test('窄到最小侧栏与视频区都放不下时仍保住侧栏下限', () {
      // 500 - 320 = 180 < 240：视频区继续缩，侧栏不破下限。
      expect(
        resolveLiveRoomSidebarWidth(desired: 400, availableWidth: 500),
        kLiveRoomSidebarMinWidth,
      );
    });
  });

  group('聊天页签保活', () {
    setUp(() {
      Get.testMode = true;
      Get.put<AppSettingsController>(_FakeSettings());
    });

    tearDown(Get.reset);

    testWidgets('切到 SC 再返回时复用聊天列表 State', (tester) async {
      final room = Get.put<LiveRoomController>(_FakeRoom());
      room.messages.addAll(
        List.generate(
          30,
          (index) => LiveMessage(
            type: LiveMessageType.chat,
            userName: '用户$index',
            message: '消息$index',
            color: LiveMessageColor.white,
          ),
        ),
      );
      const page = LiveRoomPage();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                Builder(builder: page.buildMessageArea),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      final before = tester.element(find.byType(ListView));

      await tester.tap(find.text('SC'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('聊天'));
      await tester.pumpAndSettle();

      final after = tester.element(find.byType(ListView).first);
      expect(
        identical(before, after),
        isTrue,
        reason: '切回聊天不应重新挂载整棵消息列表',
      );
    });
  });

  group('横屏骨架几何', () {
    setUp(() {
      Get.testMode = true;
      Get.put<AppSettingsController>(_FakeSettings());
      // 底栏文字样式会读字体设置（`playerToolbarTextStyle`），
      // 缺它整条底栏都建不起来，几何也就无从量起。
      Get.put<AppStyleSettingController>(AppStyleSettingController());
    });

    tearDown(Get.reset);

    /// 校验侧栏左缘紧贴视频区右缘，交界处无额外空带。
    testWidgets('侧栏紧贴视频区右缘，交界处没有空带', (tester) async {
      Get.put<LiveRoomController>(_FakeRoom());
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => const _LayoutProbePage().buildTabletUI(context),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final video = tester.getRect(find.byKey(_LayoutProbePage.videoKey));
      final chat = tester.getRect(find.byKey(_LayoutProbePage.chatKey));
      expect(
        chat.left,
        video.right,
        reason: '侧栏左缘应等于视频区右缘，中间不留空带',
      );
    });
  });

  group('竖屏骨架与 AppBar 开关', () {
    setUp(() {
      Get.testMode = true;
      Get.put<AppSettingsController>(_FakeSettings());
      Get.put<AppStyleSettingController>(AppStyleSettingController());
    });

    tearDown(Get.reset);

    testWidgets('横竖屏 AppBar 均展示聊天面板开关并切换图标方向与文案', (tester) async {
      final room = Get.put<LiveRoomController>(_FakeRoom());
      const page = _LayoutProbePage();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              actions: page.buildAppbarActions(orientation: Orientation.portrait),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final toggle = find.byKey(const ValueKey('live-room-chat-toggle'));
      expect(toggle, findsOneWidget);
      expect(find.byIcon(Icons.keyboard_double_arrow_down), findsOneWidget);
      expect(tester.widget<IconButton>(toggle).tooltip, '收起聊天面板');

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(room.sidebarVisible.value, isFalse);
      expect(find.byIcon(Icons.keyboard_double_arrow_up), findsOneWidget);
      expect(tester.widget<IconButton>(toggle).tooltip, '展开聊天面板');

      // 横屏使用左右箭头
      room.sidebarVisible.value = true;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              actions: page.buildAppbarActions(orientation: Orientation.landscape),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.keyboard_double_arrow_right), findsOneWidget);
      expect(tester.widget<IconButton>(toggle).tooltip, '收起右侧聊天面板');

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.keyboard_double_arrow_left), findsOneWidget);
      expect(tester.widget<IconButton>(toggle).tooltip, '展开右侧聊天面板');
    });

    testWidgets('竖屏收起聊天面板后视频区扩展至底栏上方，再展开恢复 16:9', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final room = Get.put<LiveRoomController>(_FakeRoom());
      const page = _LayoutProbePage();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              title: const Text('直播间'),
              actions: page.buildAppbarActions(orientation: Orientation.portrait),
            ),
            body: Builder(builder: page.buildPhoneUI),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final initialVideo = tester.getRect(find.byKey(_LayoutProbePage.videoKey));
      final initialPanel = tester.getSize(find.byType(CollapsiblePanel));
      expect(
        initialVideo.height,
        moreOrLessEquals(390 * 9 / 16, epsilon: 0.5),
        reason: '展开态视频区应保持 16:9 高度',
      );
      expect(initialPanel.height, greaterThan(0));
      final totalStageHeight = initialVideo.height + initialPanel.height;

      await tester.tap(find.byKey(const ValueKey('live-room-chat-toggle')));
      await tester.pumpAndSettle();

      final collapsedVideo = tester.getRect(find.byKey(_LayoutProbePage.videoKey));
      final collapsedPanel = tester.getSize(find.byType(CollapsiblePanel));
      expect(room.sidebarVisible.value, isFalse);
      expect(collapsedPanel.height, lessThan(0.5));
      expect(
        collapsedVideo.height,
        moreOrLessEquals(totalStageHeight, epsilon: 0.5),
        reason: '收起态视频区应占满 AppBar 与底栏之间的高度',
      );

      await tester.tap(find.byKey(const ValueKey('live-room-chat-toggle')));
      await tester.pumpAndSettle();

      final restoredVideo = tester.getRect(find.byKey(_LayoutProbePage.videoKey));
      final restoredPanel = tester.getSize(find.byType(CollapsiblePanel));
      expect(restoredVideo.height, moreOrLessEquals(initialVideo.height, epsilon: 0.5));
      expect(restoredPanel.height, moreOrLessEquals(initialPanel.height, epsilon: 0.5));
    });
  });
}
