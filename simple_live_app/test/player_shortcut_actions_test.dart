// 快捷键**执行层**的行为回归：按键真的到得了播放器，动作真的落在实体上。
//
// 1. G 的开关语义：换台面板挂着时再按要收起。判定不能只看「右侧有没有面板」
//    ——清晰度／线路／弹幕设置也住在同一个 keepSingle 容器里，G 只该收换台那块。
// 2. I 的统计信息：按设置的后端翻 OSD 开关（这里走默认的 app 后端）。
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_surfaces.dart';
import 'package:simple_live_app/modules/live_room/player/player_quality_line_view.dart';
import 'package:simple_live_app/modules/live_room/player/player_shortcuts.dart';

/// 只要状态，不要播放器：快捷键的换台分支只读窗口级旗标。
class _FakeRoom extends LiveRoomController {
  _FakeRoom() : super(pSite: Sites.allSites.values.first, pRoomId: "r1");

  @override
  Future<void> applyTargetVolume() async {}
}

/// 跳过本地存储（Hive 在 widget test 的 fake-async 环境下不可用）。
class _FakeSettings extends AppSettingsController {
  @override
  // ignore: must_call_super
  Future<void> onInit() async {}
}

void main() {
  setUp(() {
    Get.testMode = true;
    Get.put<AppSettingsController>(_FakeSettings());
  });

  tearDown(() {
    Get.reset();
  });

  /// SmartDialog 需要 attach 到 Overlay 上：与 `main.dart` 同款 observer + builder。
  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      GetMaterialApp(
        navigatorObservers: [FlutterSmartDialog.observer],
        builder: FlutterSmartDialog.init(),
        home: const Scaffold(body: SizedBox()),
      ),
    );
  }

  /// 把快捷键挂上，并让玩家节点拿到焦点（进直播间后的常态）。
  Future<void> pumpPlayer(WidgetTester tester, LiveRoomController room) async {
    await tester.pumpWidget(
      GetMaterialApp(
        navigatorObservers: [FlutterSmartDialog.observer],
        builder: FlutterSmartDialog.init(),
        home: Scaffold(
          body: PlayerShortcuts(controller: room, child: const SizedBox.expand()),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('右侧面板：打开后能认出，关闭后认不出', (tester) async {
    await pumpApp(tester);

    Utils.showRightDialog(title: kFollowUserPanelTitle, child: const Text("panel"));
    await tester.pump();
    expect(Utils.isRightDialogOpen(kFollowUserPanelTitle), isTrue);
    expect(Utils.isRightDialogOpen("清晰度"), isFalse, reason: '标题不同就不是同一块面板');

    Utils.hideRightDialog();
    await tester.pump(const Duration(milliseconds: 300));
    expect(Utils.isRightDialogOpen(kFollowUserPanelTitle), isFalse);
  });

  testWidgets('keepSingle 换内容：旧标题失效，新标题生效', (tester) async {
    await pumpApp(tester);

    Utils.showRightDialog(title: kFollowUserPanelTitle, child: const Text("follow"));
    await tester.pump();
    expect(Utils.isRightDialogOpen(kFollowUserPanelTitle), isTrue);

    // 同一个右侧容器被换成清晰度：换台那块已经不在了，G 不该把清晰度误关。
    Utils.showRightDialog(title: "清晰度", child: const Text("quality"));
    await tester.pump();
    expect(Utils.isRightDialogOpen(kFollowUserPanelTitle), isFalse);
    expect(Utils.isRightDialogOpen("清晰度"), isTrue);

    Utils.hideRightDialog();
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('G 开着换台面板时再按一次：面板收起（键真的到得了播放器）', (tester) async {
    final room = _FakeRoom();
    room.fullScreenState.value = true; // 换台面板只在全屏／格子宿主存在
    await pumpPlayer(tester, room);

    // 面板先直接打开：这条只钉「再按一次收起」，开的那条由既有路径负责。
    Utils.showRightDialog(title: kFollowUserPanelTitle, child: const Text("panel"));
    await tester.pump();
    expect(Utils.isRightDialogOpen(kFollowUserPanelTitle), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      Utils.isRightDialogOpen(kFollowUserPanelTitle),
      isFalse,
      reason: '再按 G 应当收起面板，而不是 keepSingle 原地重画一遍',
    );
  });

  testWidgets('I 切换统计信息：默认 app 后端翻 showOSDStats，再按一次关闭', (tester) async {
    final room = _FakeRoom();
    await pumpPlayer(tester, room);

    expect(room.showOSDStats.value, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pump();
    expect(room.showOSDStats.value, isTrue, reason: 'I 要打开统计信息');

    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pump();
    expect(room.showOSDStats.value, isFalse, reason: '再按一次要关上，而不是只能开不能关');
  });

  testWidgets('Q 开着清晰度右侧面板时再按一次：面板收起', (tester) async {
    final room = _FakeRoom();
    room.fullScreenState.value = true;
    await pumpPlayer(tester, room);

    Utils.showRightDialog(title: kQualityPanelTitle, child: const Text("quality"));
    await tester.pump();
    expect(Utils.isRightDialogOpen(kQualityPanelTitle), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(Utils.isRightDialogOpen(kQualityPanelTitle), isFalse, reason: '再按 Q 应当收起，而不是原地重画');
  });

  testWidgets('Q 开着清晰度底部抽屉时再按一次：抽屉收起', (tester) async {
    final room = _FakeRoom();
    await pumpPlayer(tester, room);

    // 窗口化／竖屏落的是模态底部抽屉：路由接管焦点，收起循环由抽屉自己认键。
    room.showQualitySheet();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text("清晰度与线路"), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text("清晰度与线路"), findsNothing, reason: '抽屉里的 Q 要能收起它自己');
  });

  testWidgets('清晰度与线路共用一个选择面板', (tester) async {
    final room = _FakeRoom();
    room.qualities.addAll([
      LivePlayQuality(quality: '原画', data: const {}),
      LivePlayQuality(quality: '高清', data: const {}),
    ]);
    room.playUrls.addAll(['https://cdn.example/a.flv', 'https://cdn.example/b.flv']);
    room.currentQuality = 0;
    room.currentLineIndex = 0;
    await pumpPlayer(tester, room);

    room.showQualityLineSheet();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('清晰度与线路'), findsOneWidget);
    expect(find.text('清晰度'), findsOneWidget);
    expect(find.text('线路'), findsOneWidget);
    expect(find.text('原画'), findsOneWidget);
    expect(find.text('高清'), findsOneWidget);
    expect(find.text('线路1'), findsOneWidget);
    expect(find.text('线路2'), findsOneWidget);
  });

  testWidgets('清晰度与线路面板的分隔留白一致，选项行等高', (tester) async {
    final room = _FakeRoom();
    room.qualities.addAll([
      LivePlayQuality(quality: '原画', data: const {}),
      LivePlayQuality(quality: '高清', data: const {}),
    ]);
    room.playUrls.addAll(['https://cdn.example/a.flv', 'https://cdn.example/b.flv']);
    await pumpPlayer(tester, room);

    room.showQualityLineSheet();
    await tester.pumpAndSettle();

    final dividers = find.byType(Divider);
    expect(dividers, findsNWidgets(2), reason: '底栏标题与内容分组各有一条分隔线');
    final sheetHeaderDivider = tester.getRect(dividers.at(0));
    final groupDivider = tester.getRect(dividers.at(1));
    final qualityHeader = tester.getRect(find.byKey(PlayerQualityLineView.qualityHeaderKey));
    final lineHeader = tester.getRect(find.byKey(PlayerQualityLineView.lineHeaderKey));

    final qualityLead = qualityHeader.top - sheetHeaderDivider.bottom;
    final lineLead = lineHeader.top - groupDivider.bottom;
    expect(qualityLead, moreOrLessEquals(PlayerQualityLineView.sectionLead, epsilon: 0.1));
    expect(lineLead, moreOrLessEquals(PlayerQualityLineView.sectionLead, epsilon: 0.1));
    expect(qualityLead, moreOrLessEquals(lineLead, epsilon: 0.01), reason: '两条分隔线到分组标题的留白必须一致');

    expect(
      tester.getSize(find.byKey(const ValueKey('quality-option-0'))).height,
      PlayerQualityLineView.rowHeight,
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('line-option-0'))).height,
      PlayerQualityLineView.rowHeight,
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('line-kind-0'))),
      const Size(48, 28),
      reason: '线路类型徽标不能被 trailing 插槽纵向拉伸成整行高度',
    );

    final lineRow = find.byKey(const ValueKey('line-option-0'));
    final rowRect = tester.getRect(lineRow);
    final badgeRect = tester.getRect(find.byKey(const ValueKey('line-kind-0')));
    expect(
      rowRect.contains(badgeRect.topLeft) && rowRect.contains(badgeRect.bottomRight),
      isTrue,
      reason: 'hover 背景与线路徽标都必须收在本行 56dp 边界内',
    );
  });
}
