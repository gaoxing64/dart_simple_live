// 校验 `LiveRoomController.buildDanmuSettingsBody` 在桌面与移动端 surface 下的
// `perStreamerShield` 行为：桌面开启按主播屏蔽入口，移动端默认走全局屏蔽设置页。
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_controller.dart';
import 'package:simple_live_app/modules/settings/danmu_settings_page.dart';
import 'package:simple_live_app/widgets/settings/settings_switch.dart';

/// 跳过本地存储（Hive 在 widget test 的 fake-async 环境下不可用）。
/// `DanmuSettingsView` 是 `GetView<AppSettingsController>`，build 时逐项读设置值。
class _FakeSettings extends AppSettingsController {
  @override
  // ignore: must_call_super
  Future<void> onInit() async {}

  @override
  void setDanmuFormatColorEnable(bool e) {
    danmuFormatColorEnable.value = e;
  }
}

/// 被测的那一格：空掉两处真依赖——下发音量给 mpv，以及屏蔽面板本身（它要
/// `followUserBlock` 与底部抽屉路由）。记录调用次数就是本用例的断言目标：
/// 面板必须开在**这一格**上，即那条 action 的 `target`，而不是页面主格。
class _FakeTile extends LiveRoomController {
  _FakeTile()
      : super(
          pSite: Sites.allSites.values.first,
          pRoomId: "r1",
          isSecondaryTile: true,
          tileSlot: 1,
        ) {
    // `danmakuController` 是 `late` 字段，真机由播放器建好弹幕视图时回填；
    // 本体只把它转交给 `DanmuSettingsView`，测试里给一个已赋值的 null 就够。
    danmakuController = null;
  }

  int shieldCalls = 0;

  @override
  void showCenterTip(String text, {Duration duration = kPlayerTipDuration}) {}

  @override
  void showFollowBlockShield({bool blockWords = true}) {
    shieldCalls++;
  }
}

void main() {
  setUp(() {
    Get.testMode = true;
    Get.put<AppSettingsController>(_FakeSettings());
  });

  tearDown(() {
    Get.reset();
  });

  testWidgets('直播间弹幕设置提供当前窗格开关，不再显示全局默认开关', (tester) async {
    final tile = _FakeTile();
    tile.showDanmakuState.value = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: tile.buildDanmuSettingsBody(onDismiss: () {}),
          ),
        ),
      ),
    );

    expect(find.text('弹幕开关'), findsOneWidget);
    expect(find.text('默认开关'), findsNothing);
    var control = tester.widget<SettingsSwitch>(
      find.ancestor(of: find.text('弹幕开关'), matching: find.byType(SettingsSwitch)),
    );
    expect(control.value, isTrue);

    await tester.tap(find.text('弹幕开关'));
    await tester.pump();

    control = tester.widget<SettingsSwitch>(
      find.ancestor(of: find.text('弹幕开关'), matching: find.byType(SettingsSwitch)),
    );
    expect(control.value, isFalse);
    expect(tile.showDanmakuState.value, isFalse);
  });

  testWidgets('格式化颜色默认关闭，点击后同步更新设置状态', (tester) async {
    final settings = Get.find<AppSettingsController>();
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DanmuSettingsView(),
          ),
        ),
      ),
    );

    final title = find.text('格式化颜色');
    await tester.ensureVisible(title);
    var switchWidget = tester.widget<SettingsSwitch>(
      find.ancestor(of: title, matching: find.byType(SettingsSwitch)),
    );
    expect(switchWidget.value, isFalse);

    await tester.tap(title);
    await tester.pump();

    switchWidget = tester.widget<SettingsSwitch>(
      find.ancestor(of: title, matching: find.byType(SettingsSwitch)),
    );
    expect(settings.danmuFormatColorEnable.value, isTrue);
    expect(switchWidget.value, isTrue);
  });

  testWidgets('桌面那层带屏蔽入口：先收起当前层，再开这一格的屏蔽面板', (tester) async {
    final tile = _FakeTile();
    var dismissCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          // 本体是一份长清单，滚动容器只为避免测试画布上的 RenderFlex 溢出，
          // 屏蔽那颗在清单最上方，本来就在视口内。
          body: SingleChildScrollView(
            child: tile.buildDanmuSettingsBody(
              onDismiss: () => dismissCalls++,
              // 桌面 surface 的调用形态（`invokePlayerAction` 那条臂就是这么传的）
              perStreamerShield: true,
            ),
          ),
        ),
      ),
    );

    expect(
      find.text("关键词屏蔽"),
      findsOneWidget,
      reason: '桌面抽屉丢掉的就是这条入口',
    );

    await tester.tap(find.text("关键词屏蔽"));
    await tester.pump();

    expect(
      dismissCalls,
      1,
      reason: '进了屏蔽面板却把上一层弹幕设置留着，两层叠着挡画面',
    );
    expect(
      tile.shieldCalls,
      1,
      reason: '屏蔽面板没开在这条 action 的 target（这一格）上',
    );
  });

  // 移动端单画面默认不开启按主播屏蔽入口，点击「关键词屏蔽」走全局屏蔽设置页路由。
  testWidgets('移动端那层没有按主播的屏蔽入口：这一格的面板不被打开', (tester) async {
    final tile = _FakeTile();
    var dismissCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            // 移动端 surface 的调用形态：只给怎么收这层，不给屏蔽入口（默认关）。
            child: tile.buildDanmuSettingsBody(
              onDismiss: () => dismissCalls++,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text("关键词屏蔽"));
    await tester.pump();

    // 走的是全局那条路由，本 harness 里没有 `kSettingsDanmuShield` 这个命名路由，
    // 报错/空返回都只说明「没开这一格的面板」；先把它 drain 掉，别算成用例失败。
    tester.takeException();

    expect(
      tile.shieldCalls,
      0,
      reason: '移动端 surface 不应打开按主播屏蔽面板',
    );
    expect(
      dismissCalls,
      0,
      reason: '同上：入口没接线就不该先把上一层收掉',
    );
  });
}
