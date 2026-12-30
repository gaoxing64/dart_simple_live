import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/models/db/follow_user_block.dart';
import 'package:simple_live_app/models/layout/live_room_panel_layout.dart';
import 'package:simple_live_app/models/layout/multi_play_layout.dart';
import 'package:simple_live_app/models/layout/sidebar_layout.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_bar.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_surfaces.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';
import 'package:simple_live_app/modules/live_room/player/player_controller.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/widgets/settings/settings_number.dart';
import 'package:simple_live_app/widgets/spring_bottom_sheet.dart';

class _FakeSettings extends AppSettingsController {
  @override
  // ignore: must_call_super
  Future<void> onInit() async {}
}

class _FakeFollowService extends FollowService {
  @override
  // ignore: must_call_super
  Future<void> onInit() async {}

  @override
  Future<void> refresh() async {}
}

class _FakeRoom extends LiveRoomController {
  _FakeRoom() : super(pSite: Sites.allSites.values.first, pRoomId: 'panel-test') {
    danmakuController = null;
    followUserBlock.value = FollowUserBlock(
      id: 'b_panel-test',
      roomId: 'panel-test',
      siteId: Sites.allSites.values.first.id,
      blockWords: [],
      blockAccounts: [],
    );
  }

  @override
  Future<void> applyTargetVolume() async {}

  @override
  void showCenterTip(String text, {Duration duration = kPlayerTipDuration}) {}

  @override
  Widget buildDebugInfoBody() {
    return ListView.builder(
      itemCount: 20,
      itemBuilder: (_, i) => ListTile(title: Text('调试项 $i')),
    );
  }

  @override
  void onClose() {}
}

void main() {
  setUp(() {
    Get.testMode = true;
    Get.put<AppSettingsController>(_FakeSettings());
    Get.put<FollowService>(_FakeFollowService());
  });

  tearDown(Get.reset);

  group('live_room_panel_layout 纯算术', () {
    test('横屏视口一律走右侧面板，竖屏视口回退底部抽屉', () {
      for (final size in const [
        Size(1920, 1080),
        Size(1280, 720),
        Size(851, 393),
        Size(667, 375),
        Size(480, 270),
        Size(1024, 768),
      ]) {
        expect(
          resolveLiveRoomPanelLayout(viewportSize: size).useRightPanel,
          isTrue,
          reason: '$size',
        );
      }
      for (final size in const [
        Size(390, 844),
        Size(360, 640),
        Size(600, 700),
        Size(270, 480),
      ]) {
        expect(
          resolveLiveRoomPanelLayout(viewportSize: size).useRightPanel,
          isFalse,
          reason: '$size',
        );
      }
    });

    test('横屏窗口化侧栏展开时给出 rightPanelMatchWidth，全屏或收起时为 null', () {
      final expanded = resolveLiveRoomPanelLayout(
        viewportSize: const Size(1280, 720),
        fullScreen: false,
        sidebarVisible: true,
        desiredSidebarWidth: 360,
      );
      expect(
        expanded.rightPanelMatchWidth,
        resolveLiveRoomSidebarWidth(desired: 360, availableWidth: 1280),
      );

      final collapsed = resolveLiveRoomPanelLayout(
        viewportSize: const Size(1280, 720),
        fullScreen: false,
        sidebarVisible: false,
        desiredSidebarWidth: 360,
      );
      expect(collapsed.rightPanelMatchWidth, isNull);

      final fullscreen = resolveLiveRoomPanelLayout(
        viewportSize: const Size(1280, 720),
        fullScreen: true,
        sidebarVisible: true,
        desiredSidebarWidth: 360,
      );
      expect(fullscreen.rightPanelMatchWidth, isNull);
    });

    test('右侧面板宽度约束：安全区半屏上限、贴合侧栏与极窄小窗不溢出', () {
      // 手机横屏 + 右侧挖孔
      expect(
        resolveRightPanelWidth(
          preferredWidth: 400,
          viewportWidth: 852,
          rightInset: 59,
        ),
        lessThanOrEqualTo(852 * kRightPanelMaxViewportFraction),
      );
      expect(
        resolveRightPanelWidth(
          preferredWidth: 400,
          viewportWidth: 667,
          rightInset: 44,
        ),
        lessThanOrEqualTo(667 * kRightPanelMaxViewportFraction),
      );

      // 桌面窗口化侧栏展开
      expect(
        resolveRightPanelWidth(
          preferredWidth: 400,
          viewportWidth: 1280,
          matchWidth: 300,
        ),
        300,
      );
      expect(
        resolveRightPanelWidth(
          preferredWidth: 320,
          viewportWidth: 1280,
          matchWidth: 450,
        ),
        320,
      );
      expect(
        resolveRightPanelWidth(
          preferredWidth: 360,
          viewportWidth: 1280,
          matchWidth: 240,
        ),
        kRightPanelSidebarMinWidth,
      );

      // 极窄小窗：保留最小内容宽（不超过视口）
      expect(
        resolveRightPanelWidth(preferredWidth: 400, viewportWidth: 320),
        kRightPanelMinContentWidth,
      );
      expect(
        resolveRightPanelWidth(preferredWidth: 400, viewportWidth: 220),
        220,
      );
    });

    test('竖屏窗口化底部限高不越过视频下沿且不低于下限', () {
      final phone = resolveLiveRoomPanelLayout(
        viewportSize: const Size(390, 844),
        topPadding: 44,
      );
      const phoneVideoH = 390 * 9 / 16;
      expect(
        phone.bottomSheetMaxHeight,
        lessThanOrEqualTo(844 - 44 - kToolbarHeight - phoneVideoH + 0.01),
      );
      expect(
        phone.bottomSheetMaxHeight,
        greaterThanOrEqualTo(kMinLiveRoomBottomSheetHeight),
      );

      final fold = resolveLiveRoomPanelLayout(
        viewportSize: const Size(600, 700),
      );
      const foldVideoH = 600 * 9 / 16;
      expect(
        fold.bottomSheetMaxHeight,
        lessThanOrEqualTo(700 - kToolbarHeight - foldVideoH + 0.01),
      );

      final multi = resolveLiveRoomPanelLayout(
        viewportSize: const Size(390, 844),
        topPadding: 44,
        multiPlayRows: 2,
      );
      final multiVideoH = resolvePortraitVideoHeight(
        screenW: 390,
        screenH: 844,
        rows: 2,
      )!;
      expect(
        multi.bottomSheetMaxHeight,
        lessThanOrEqualTo(844 - 44 - kToolbarHeight - multiVideoH + 0.01),
      );
      expect(
        multi.bottomSheetMaxHeight,
        greaterThanOrEqualTo(kMinLiveRoomBottomSheetHeight),
      );
    });
  });

  group('Widget 端到端回归', () {
    Future<void> pumpApp(
      WidgetTester tester, {
      required Size size,
      Widget child = const SizedBox(),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.view.resetViewInsets();
      });
      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppStyle.light(),
          navigatorObservers: [FlutterSmartDialog.observer],
          builder: FlutterSmartDialog.init(),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(body: Center(child: child)),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('手机横屏全屏点击更多并切换多个二级面板均为右侧面板且不超半屏', (tester) async {
      final room = _FakeRoom()
        ..fullScreenState.value = true
        ..qualities.add(LivePlayQuality(quality: '原画', data: const {}))
        ..playUrls.add('https://cdn.example/a.flv');
      addTearDown(room.onClose);

      const items = [
        PlayerAction(id: PlayerActionId.quality, title: '清晰度与线路'),
        PlayerAction(id: PlayerActionId.danmakuSettings, title: '弹幕设置'),
        PlayerAction(id: PlayerActionId.debugInfo, title: '播放信息'),
        PlayerAction(id: PlayerActionId.autoExit, title: '定时关闭'),
      ];
      await pumpApp(
        tester,
        size: const Size(851, 393),
        child: PlayerOverflowButton(
          host: PlayerHost.fullscreen,
          target: room,
          page: room,
          overflow: items,
          buttonStyle: playerActionIconStyle(),
        ),
      );

      await tester.tap(find.byTooltip('更多'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(BottomSheet), findsNothing);
      expect(Utils.isRightDialogOpen('更多'), isTrue);
      final menuWidth = tester
          .getSize(
            find.ancestor(of: find.text('更多'), matching: find.byType(Material)).first,
          )
          .width;
      expect(
        menuWidth,
        lessThanOrEqualTo(851 * kRightPanelMaxViewportFraction + 0.5),
      );

      for (final (label, expectedTitle) in [('清晰度与线路', kQualityPanelTitle)]) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(BottomSheet), findsNothing);
        expect(Utils.isRightDialogOpen(expectedTitle), isTrue);
      }

      // 原地切换其他二级面板，确保无 BottomSheet
      showDanmakuSettings(room, perStreamerShield: true);
      await tester.pumpAndSettle();
      expect(Utils.isRightDialogOpen('弹幕设置'), isTrue);
      expect(find.byType(BottomSheet), findsNothing);

      showDebugInfoPanel(room);
      await tester.pumpAndSettle();
      expect(Utils.isRightDialogOpen('播放信息'), isTrue);
      expect(find.byType(BottomSheet), findsNothing);

      showAutoExitPanel(room);
      await tester.pumpAndSettle();
      expect(Utils.isRightDialogOpen('定时关闭'), isTrue);
      expect(find.byType(BottomSheet), findsNothing);

      Utils.hideRightDialog();
      await tester.pumpAndSettle();
    });

    testWidgets('桌面横屏看竖屏主播走右侧面板，手机竖屏全屏看竖屏主播回退底部抽屉', (tester) async {
      final room = _FakeRoom()
        ..fullScreenState.value = true
        ..isVertical.value = true;
      addTearDown(room.onClose);

      await pumpApp(tester, size: const Size(1280, 720));

      showQualityLineInfo(room);
      await tester.pumpAndSettle();
      expect(Utils.isRightDialogOpen(kQualityPanelTitle), isTrue);
      expect(find.byType(BottomSheet), findsNothing);

      showFollowUser(room);
      await tester.pumpAndSettle();
      expect(Utils.isRightDialogOpen(kFollowUserPanelTitle), isTrue);
      expect(find.byType(BottomSheet), findsNothing);

      showDanmakuSettings(room);
      await tester.pumpAndSettle();
      expect(Utils.isRightDialogOpen('弹幕设置'), isTrue);
      expect(find.byType(BottomSheet), findsNothing);

      showScaleModeInfo(room);
      await tester.pumpAndSettle();
      expect(Utils.isRightDialogOpen(room.scaleModeSheetTitle), isTrue);
      expect(find.byType(BottomSheet), findsNothing);

      Utils.hideRightDialog();
      await tester.pumpAndSettle();

      await pumpApp(tester, size: const Size(390, 844));
      showQualityLineInfo(room);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      Get.back();
      await tester.pumpAndSettle();

      showFollowUser(room);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      Get.back();
      await tester.pumpAndSettle();
    });

    testWidgets('折叠屏竖屏窗口化长列表底部抽屉不越过视频下沿', (tester) async {
      final room = _FakeRoom()..fullScreenState.value = false;
      addTearDown(room.onClose);

      await pumpApp(tester, size: const Size(600, 700));
      showDebugInfoPanel(room);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final sheetRect = tester.getRect(find.byType(BottomSheet));
      const videoBottom = kToolbarHeight + 600 * 9 / 16;
      expect(sheetRect.top, greaterThanOrEqualTo(videoBottom - 0.5));

      Get.back();
      await tester.pumpAndSettle();
    });

    testWidgets('右侧面板保留 MediaQuery 且软键盘抬起时输入框不被遮挡', (tester) async {
      final room = _FakeRoom()..fullScreenState.value = true;
      addTearDown(room.onClose);

      await pumpApp(tester, size: const Size(851, 393));
      showFollowBlockShieldPanel(room);
      await tester.pumpAndSettle();

      final mq = MediaQuery.of(tester.element(find.byType(TextField)));
      expect(mq.size.width, 851);
      expect(mq.size.height, 393);

      tester.view.viewInsets = const FakeViewPadding(bottom: 180);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.byType(TextField)).bottom,
        lessThanOrEqualTo(393 - 180),
      );

      Utils.hideRightDialog();
      await tester.pumpAndSettle();
    });

    testWidgets('SettingsNumber 在右侧面板内行内展开滑块，在普通页面仍弹弹簧底部面板', (tester) async {
      var val = 20;
      await pumpApp(
        tester,
        size: const Size(851, 393),
        child: StatefulBuilder(
          builder: (context, setState) => SettingsNumber(
            title: '普通页数字项',
            value: val,
            min: 0,
            max: 100,
            step: 5,
            onChanged: (v) => setState(() => val = v),
          ),
        ),
      );

      // 普通页面 → 弹出 SheetContainer
      await tester.tap(find.text('普通页数字项'));
      await tester.pumpAndSettle();
      expect(find.byType(SheetContainer), findsOneWidget);
      Get.back();
      await tester.pumpAndSettle();

      // 右侧面板内 → 行内展开 Slider，不弹 SheetContainer
      Utils.showRightDialog(
        title: '测试面板',
        child: StatefulBuilder(
          builder: (context, setState) => ListView(
            children: [
              SettingsNumber(
                title: '面板数字项',
                value: val,
                min: 0,
                max: 100,
                step: 5,
                onChanged: (v) => setState(() => val = v),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Slider), findsNothing);
      await tester.tap(find.text('面板数字项'));
      await tester.pumpAndSettle();
      expect(find.byType(Slider), findsOneWidget);
      expect(find.byType(SheetContainer), findsNothing);

      final slider = tester.widget<Slider>(find.byType(Slider));
      slider.onChanged?.call(52);
      await tester.pump();
      expect(val, 50, reason: '应按 step=5 对齐');

      Utils.hideRightDialog();
      await tester.pumpAndSettle();
    });
  });
}
