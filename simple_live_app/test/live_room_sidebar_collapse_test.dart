// 右侧聊天面板的收起/展开：AppBar 那颗开关只翻一个 RxBool，真正的过渡在这里。
//
// 钉三件事：
// ① 收起/展开是**动画**（中途宽度落在两端之间），不是一帧换形态；
// ② 动画途中内容不重排（`OverflowBox` 固定排版宽度），否则聊天气泡会逐帧换行；
// ③ 拖分隔条改宽度时不经过隐式动画——每像素都在改目标值，追目标的动画会发黏。
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/modules/live_room/live_room_page.dart';

const double _panelWidth = 320;
const Key _contentKey = ValueKey("chat-panel-content");

Widget _host({required bool visible, double width = _panelWidth}) {
  return MaterialApp(
    home: Scaffold(
      body: Row(
        children: [
          const Expanded(child: SizedBox()),
          CollapsibleSidebar(
            visible: visible,
            width: width,
            child: Container(key: _contentKey, color: Colors.black),
          ),
        ],
      ),
    ),
  );
}

void main() {
  testWidgets('展开时侧栏占满配置宽度', (tester) async {
    await tester.pumpWidget(_host(visible: true));

    expect(
      tester.getSize(find.byType(CollapsibleSidebar)).width,
      _panelWidth,
    );
  });

  testWidgets('收起是平滑过渡，内容不跟着变窄重排', (tester) async {
    await tester.pumpWidget(_host(visible: true));
    await tester.pumpWidget(_host(visible: false));

    // 动画跑一半：宽度必须已经在收、但还没收完。
    await tester.pump(const Duration(milliseconds: 100));
    final midWidth = tester.getSize(find.byType(CollapsibleSidebar)).width;
    expect(midWidth, greaterThan(0));
    expect(
      midWidth,
      lessThan(_panelWidth),
      reason: '收起必须是一段过渡，不能一帧归零',
    );
    expect(
      tester.getSize(find.byKey(_contentKey)).width,
      _panelWidth,
      reason: '动画途中内容仍按展开宽度排版，避免逐帧换行',
    );

    await tester.pump(const Duration(milliseconds: 200));
    expect(
      tester.getSize(find.byType(CollapsibleSidebar)).width,
      lessThan(0.5),
    );
    // 收完不卸载内容：再展开时滚动位置与局部 State 还在。
    expect(find.byKey(_contentKey), findsOneWidget);
  });

  testWidgets('再展开回到原宽度', (tester) async {
    await tester.pumpWidget(_host(visible: false));
    expect(
      tester.getSize(find.byType(CollapsibleSidebar)).width,
      lessThan(0.5),
      reason: '首次构建就收起时不该从头播一遍动画',
    );

    await tester.pumpWidget(_host(visible: true));
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      tester.getSize(find.byType(CollapsibleSidebar)).width,
      greaterThan(0),
    );

    await tester.pump(const Duration(milliseconds: 200));
    expect(
      tester.getSize(find.byType(CollapsibleSidebar)).width,
      _panelWidth,
    );
  });

  testWidgets('拖分隔条改宽度立即生效，不追动画', (tester) async {
    await tester.pumpWidget(_host(visible: true));
    await tester.pumpWidget(_host(visible: true, width: 260));

    expect(
      tester.getSize(find.byType(CollapsibleSidebar)).width,
      260,
      reason: '拖动期间每个像素都写一次宽度，不能被 220ms 的动画拖慢',
    );
    // 内容也立刻按新宽度排版。
    expect(tester.getSize(find.byKey(_contentKey)).width, 260);
  });

  group('纵向收起面板（竖屏聊天区）', () {
    const double panelHeight = 400;

    Widget verticalHost({required bool visible, double height = panelHeight}) {
      return MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const Expanded(child: SizedBox()),
              CollapsiblePanel(
                axis: Axis.vertical,
                visible: visible,
                extent: height,
                child: Container(key: _contentKey, color: Colors.black),
              ),
            ],
          ),
        ),
      );
    }

    testWidgets('展开时占满配置高度', (tester) async {
      await tester.pumpWidget(verticalHost(visible: true));

      expect(
        tester.getSize(find.byType(CollapsiblePanel)).height,
        panelHeight,
      );
    });

    testWidgets('收起是平滑过渡，内容不跟着变矮重排且保持挂载', (tester) async {
      await tester.pumpWidget(verticalHost(visible: true));
      await tester.pumpWidget(verticalHost(visible: false));

      await tester.pump(const Duration(milliseconds: 100));
      final midHeight = tester.getSize(find.byType(CollapsiblePanel)).height;
      expect(midHeight, greaterThan(0));
      expect(midHeight, lessThan(panelHeight));
      expect(
        tester.getSize(find.byKey(_contentKey)).height,
        panelHeight,
        reason: '动画途中内容仍按展开高度排版，避免逐帧挤压溢出',
      );

      await tester.pump(const Duration(milliseconds: 200));
      expect(
        tester.getSize(find.byType(CollapsiblePanel)).height,
        lessThan(0.5),
      );
      expect(find.byKey(_contentKey), findsOneWidget);
    });

    testWidgets('再展开回到原高度且尺寸调整立即生效', (tester) async {
      await tester.pumpWidget(verticalHost(visible: false));
      expect(
        tester.getSize(find.byType(CollapsiblePanel)).height,
        lessThan(0.5),
      );

      await tester.pumpWidget(verticalHost(visible: true));
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        tester.getSize(find.byType(CollapsiblePanel)).height,
        greaterThan(0),
      );

      await tester.pump(const Duration(milliseconds: 200));
      expect(
        tester.getSize(find.byType(CollapsiblePanel)).height,
        panelHeight,
      );

      await tester.pumpWidget(verticalHost(visible: true, height: 320));
      expect(
        tester.getSize(find.byType(CollapsiblePanel)).height,
        320,
      );
      expect(tester.getSize(find.byKey(_contentKey)).height, 320);
    });
  });
}
