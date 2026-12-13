import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:livecore/livecore.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/font_model.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/live_room_page.dart';
import 'package:simple_live_app/modules/live_room/player/player_controller.dart';
import 'package:simple_live_app/modules/settings/appstyle_settings/appstyle_setting_controller.dart';
import 'package:simple_live_app/modules/settings/appstyle_settings/appstyle_setting_page.dart';
import 'package:simple_live_app/modules/settings/danmu_settings_page.dart';
import 'package:simple_live_app/modules/settings/play_settings_page.dart';
import 'package:simple_live_app/modules/settings/shortcut_settings_page.dart';
import 'package:simple_live_app/widgets/settings/settings_switch.dart';

class _FakeSettings extends AppSettingsController {
  @override
  // ignore: must_call_super
  Future<void> onInit() async {}

  @override
  void setVolumeNormalize(bool e) {
    volumeNormalize.value = e;
  }
}

class _FakeRoom extends LiveRoomController {
  _FakeRoom()
      : super(
          pSite: Sites.allSites.values.first,
          pRoomId: 'settings-simplification-test',
        );

  @override
  LiveRoomController get focused => this;

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  void onClose() {}
}

class _FakeStyleController extends AppStyleSettingController {
  _FakeStyleController() {
    final font = FontModel(id: 'default', name: '默认字体', files: const [], desc: '', official: '');
    curFontModel.value = font;
    fontMap[font] = font.name;
  }
}

void _useLargeViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

SettingsSwitch _switchFor(WidgetTester tester, String title) {
  return tester.widget<SettingsSwitch>(
    find.ancestor(of: find.text(title), matching: find.byType(SettingsSwitch)),
  );
}

void main() {
  setUp(() {
    Get.testMode = true;
    Get.put<AppSettingsController>(_FakeSettings());
  });

  tearDown(Get.reset);

  test('音量均衡固定使用 -14 LUFS', () {
    expect(volumeNormalizeAF(), 'lavfi=[loudnorm=I=-14:TP=-1.5:LRA=11]');
  });

  testWidgets('直播间设置移除气泡样式但保留其他副标题', (tester) async {
    _useLargeViewport(tester);
    await tester.pumpWidget(const MaterialApp(home: PlaySettingsPage()));
    await tester.pumpAndSettle();

    expect(find.text('气泡样式'), findsNothing);
    expect(_switchFor(tester, '硬件解码').subtitle, '播放失败可尝试关闭此选项');
  });

  testWidgets('外观设置导航栏名称简化且无副标题', (tester) async {
    _useLargeViewport(tester);
    Get.put<AppStyleSettingController>(_FakeStyleController());
    await tester.pumpWidget(const MaterialApp(home: AppStyleSettingPage()));
    await tester.pumpAndSettle();

    expect(find.text('悬浮导航栏'), findsOneWidget);
    expect(find.text('悬浮 dock 导航栏'), findsNothing);
    expect(_switchFor(tester, '悬浮导航栏').subtitle, isNull);
  });

  testWidgets('弹幕设置保留原有说明副标题', (tester) async {
    _useLargeViewport(tester);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: DanmuSettingsView())),
      ),
    );
    await tester.pumpAndSettle();

    expect(_switchFor(tester, '弹幕去重').subtitle, '过滤短时间内的重复弹幕，防止刷屏');
  });

  testWidgets('键盘控制设置保留原有说明副标题', (tester) async {
    _useLargeViewport(tester);
    await tester.pumpWidget(const MaterialApp(home: ShortcutSettingsPage()));
    await tester.pumpAndSettle();

    expect(
      _switchFor(tester, '启用键盘控制').subtitle,
      '关闭后播放器不再响应任何按键，按钮提示里的按键一并隐藏（Esc 关弹窗/退全屏不受影响）',
    );
  });

  testWidgets('聊天消息始终使用气泡样式', (tester) async {
    Get.put<LiveRoomController>(_FakeRoom());
    final message = LiveMessage(
      type: LiveMessageType.chat,
      userName: '用户',
      message: '消息',
      color: LiveMessageColor.white,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(body: LiveRoomPage().buildMessageItem(message, context)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SelectableText), findsOneWidget);
    expect(
      find.byWidgetPredicate((widget) => widget is Container && widget.decoration is BoxDecoration),
      findsOneWidget,
    );
  });

  testWidgets('直播间保留音量均衡开关但移除响度档位菜单', (tester) async {
    _useLargeViewport(tester);
    Get.put<LiveRoomController>(_FakeRoom());
    const page = LiveRoomPage();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(builder: (context) => Scaffold(body: page.buildSettings(context))),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('音量均衡'), findsOneWidget);
    expect(find.text('目标响度'), findsNothing);
    expect(find.text('气泡样式'), findsNothing);
    expect(find.text('聊天动画'), findsNothing);
    expect(_switchFor(tester, '音量均衡').value, isTrue);

    await tester.tap(find.text('音量均衡'));
    await tester.pump();

    expect(Get.find<AppSettingsController>().volumeNormalize.value, isFalse);
    expect(_switchFor(tester, '音量均衡').value, isFalse);
  });
}
