import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/font_model.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/live_room_page.dart';
import 'package:simple_live_app/modules/settings/appstyle_settings/appstyle_setting_controller.dart';
import 'package:simple_live_app/modules/settings/appstyle_settings/appstyle_setting_page.dart';
import 'package:simple_live_app/widgets/filter_button.dart';

class _FakeSettings extends AppSettingsController {
  @override
  // ignore: must_call_super
  Future<void> onInit() async {}

  @override
  void setThemeMode(int e) {
    themeMode.value = AppSettingsController.normalizeThemeModeIndex(e);
  }
}

class _FakeStyleController extends AppStyleSettingController {
  _FakeStyleController() {
    final font = FontModel(id: 'default', name: '默认字体', files: const [], desc: '', official: '');
    curFontModel.value = font;
    fontMap[font] = font.name;
  }

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  void setTheme(int index) {
    Get.find<AppSettingsController>().setThemeMode(index);
  }
}

class _FakeRoom extends LiveRoomController {
  _FakeRoom()
      : super(
          pSite: Sites.allSites.values.first,
          pRoomId: 'single-line-test',
        );

  @override
  LiveRoomController get focused => this;

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  void onClose() {}
}

int _renderedLineCount(WidgetTester tester, Finder textFinder) {
  final renderObject = tester.renderObject<RenderParagraph>(textFinder);
  final plainText = renderObject.text.toPlainText();
  if (plainText.isEmpty) {
    return 0;
  }
  final boxes = renderObject.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: plainText.length),
  );
  return boxes.map((box) => box.top.round()).toSet().length;
}

void main() {
  setUp(() {
    Get.testMode = true;
    Get.put<AppSettingsController>(_FakeSettings());
    Get.put<AppStyleSettingController>(_FakeStyleController());
  });

  tearDown(Get.reset);

  group('窄屏 UI 组件防换行回归测试', () {
    for (final width in [360.0, 320.0]) {
      testWidgets('外观设置主题 SegmentedButton 在 ${width.toInt()}dp 宽度下三项均保持单行', (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppStyle.darkTheme(),
            home: const AppStyleSettingPage(),
          ),
        );
        await tester.pumpAndSettle();

        for (final label in ['跟随系统', '浅色模式', '深色模式']) {
          final finder = find.text(label);
          expect(finder, findsOneWidget);
          expect(
            _renderedLineCount(tester, finder),
            1,
            reason: '「$label」在 ${width.toInt()}dp 宽度下不应折行',
          );
        }

        await tester.tap(find.text('深色模式'));
        await tester.pumpAndSettle();
        expect(Get.find<AppSettingsController>().themeModeIndex, 2);
      });

      testWidgets('直播间底栏按钮在 ${width.toInt()}dp 宽度下关注与取消关注均单行且等高', (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final room = Get.put<LiveRoomController>(_FakeRoom());
        room.followed.value = false;
        const page = LiveRoomPage();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppStyle.darkTheme(),
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: Builder(builder: page.buildBottomActions),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final unfollowedHeight = tester
            .getSize(find.ancestor(of: find.text('关注'), matching: find.byWidgetPredicate((w) => w is FilledButton)))
            .height;
        expect(_renderedLineCount(tester, find.text('关注')), 1);
        expect(_renderedLineCount(tester, find.text('刷新')), 1);
        expect(_renderedLineCount(tester, find.text('分享')), 1);

        room.followed.value = true;
        await tester.pumpAndSettle();

        final followedHeight = tester
            .getSize(find.ancestor(of: find.text('取消关注'), matching: find.byWidgetPredicate((w) => w is FilledButton)))
            .height;
        expect(_renderedLineCount(tester, find.text('取消关注')), 1);
        expect(_renderedLineCount(tester, find.text('刷新')), 1);
        expect(_renderedLineCount(tester, find.text('分享')), 1);
        expect(
          followedHeight,
          moreOrLessEquals(unfollowedHeight, epsilon: 0.5),
          reason: '切换关注/取消关注后胶囊按钮高度应保持一致',
        );
      });
    }

    testWidgets('直播间聊天区 SC 页签在 240dp 窄侧栏下保持单行', (tester) async {
      final room = Get.put<LiveRoomController>(_FakeRoom());
      room.superChats.addAll(
        List.generate(
          99,
          (i) => LiveSuperChatMessage(
            backgroundBottomColor: '#000000',
            backgroundColor: '#111111',
            endTime: DateTime.now(),
            message: 'sc$i',
            price: 30,
            startTime: DateTime.now(),
            face: '',
            userName: 'u$i',
          ),
        ),
      );
      const page = LiveRoomPage();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppStyle.darkTheme(),
          home: Scaffold(
            body: SizedBox(
              width: 240,
              height: 400,
              child: Column(
                children: [
                  Builder(builder: page.buildMessageArea),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final scFinder = find.text('SC(99)');
      expect(scFinder, findsOneWidget);
      expect(_renderedLineCount(tester, scFinder), 1);
    });

    testWidgets('FilterButton 长文本在窄容器中保持单行且不溢出', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppStyle.darkTheme(),
          home: const Scaffold(
            body: SizedBox(
              width: 110,
              child: FilterButton(
                text: '这是一个很长的分组名称',
                selected: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(_renderedLineCount(tester, find.text('这是一个很长的分组名称')), 1);
    });
  });
}
