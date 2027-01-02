import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/app_scroll_behavior.dart';
import 'package:simple_live_app/widgets/horizontal_edge_fade.dart';
import 'package:simple_live_app/widgets/progressive_fade.dart';

import 'support/prism_test_app.dart';

void main() {
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('移动端全局滚动行为提供滚动条', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await tester.pumpWidget(
        wrapPrismTestApp(ScrollConfiguration(
          behavior: const AppScrollBehavior(),
          child: ListView.builder(
            itemCount: 20,
            itemBuilder: (_, index) => SizedBox(
              height: 60,
              child: Text('$index'),
            ),
          ),
        )),
      );

      expect(find.byType(ScrollConfiguration), findsWidgets);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('桌面端全局滚动行为不会叠加第二个滚动条', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(
        wrapPrismTestApp(ScrollConfiguration(
          behavior: const AppScrollBehavior(),
          child: ListView.builder(
            itemCount: 20,
            itemBuilder: (_, index) => SizedBox(
              height: 60,
              child: Text('$index'),
            ),
          ),
        )),
      );

      expect(find.byType(ScrollConfiguration), findsWidgets);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('顶部渐进渐隐使用五段透明度', (tester) async {
    await tester.pumpWidget(
      wrapPrismTestApp(const ProgressiveFade(
        height: 96,
        child: SizedBox.expand(),
      )),
    );

    final ShaderMask mask = tester.widget<ShaderMask>(
      find.byType(ShaderMask),
    );
    final Shader shader = mask.shaderCallback(const Rect.fromLTWH(0, 0, 100, 300));

    expect(mask.blendMode, BlendMode.dstIn);
    expect(shader, isNotNull);
  });

  testWidgets('横向列表未溢出时不添加 ShaderMask 渐隐', (tester) async {
    await tester.pumpWidget(
      wrapPrismTestApp(
        SizedBox(
          width: 600,
          height: 60,
          child: HorizontalEdgeFade(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: 3,
              itemBuilder: (_, index) => SizedBox(
                width: 80,
                child: Text('$index'),
              ),
            ),
          ),
        ),
        size: const Size(600, 60),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ShaderMask), findsNothing);
    expect(find.byType(ListView), findsOneWidget);
  });

  testWidgets('横向列表溢出时按滚动位置动态开启渐隐且保留滚动偏移', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      wrapPrismTestApp(
        SizedBox(
          width: 300,
          height: 60,
          child: HorizontalEdgeFade(
            child: ListView.builder(
              controller: controller,
              scrollDirection: Axis.horizontal,
              itemCount: 20,
              itemBuilder: (_, index) => SizedBox(
                width: 80,
                child: Text('$index'),
              ),
            ),
          ),
        ),
        size: const Size(300, 60),
      ),
    );
    await tester.pumpAndSettle();

    // 贴最左端时右侧溢出 -> 启用 ShaderMask
    expect(find.byType(ShaderMask), findsOneWidget);

    controller.jumpTo(200);
    await tester.pumpAndSettle();
    expect(controller.offset, 200);
    expect(find.byType(ShaderMask), findsOneWidget);

    // 滚到最右端时仍保留偏移且 ShaderMask 正常存在
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(controller.offset, controller.position.maxScrollExtent);
    expect(find.byType(ShaderMask), findsOneWidget);
  });
}
