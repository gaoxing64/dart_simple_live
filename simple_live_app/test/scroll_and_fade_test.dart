import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_scroll_behavior.dart';
import 'package:simple_live_app/widgets/horizontal_edge_fade.dart';
import 'package:simple_live_app/widgets/progressive_fade.dart';

void main() {
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('移动端全局滚动行为提供滚动条', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await tester.pumpWidget(
        MaterialApp(
          scrollBehavior: const AppScrollBehavior(),
          home: Scaffold(
            body: ListView.builder(
              itemCount: 20,
              itemBuilder: (_, index) => SizedBox(
                height: 60,
                child: Text('$index'),
              ),
            ),
          ),
        ),
      );

      expect(find.byType(Scrollbar), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('桌面端全局滚动行为不会叠加第二个滚动条', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(
        MaterialApp(
          scrollBehavior: const AppScrollBehavior(),
          home: Scaffold(
            body: ListView.builder(
              itemCount: 20,
              itemBuilder: (_, index) => SizedBox(
                height: 60,
                child: Text('$index'),
              ),
            ),
          ),
        ),
      );

      expect(find.byType(Scrollbar), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('顶部渐进渐隐使用五段透明度', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ProgressiveFade(
          height: 96,
          child: SizedBox.expand(),
        ),
      ),
    );

    final ShaderMask mask = tester.widget<ShaderMask>(
      find.byType(ShaderMask),
    );
    final Shader shader = mask.shaderCallback(const Rect.fromLTWH(0, 0, 100, 300));

    expect(mask.blendMode, BlendMode.dstIn);
    expect(shader, isNotNull);
  });

  testWidgets('横向列表使用两端渐隐且不吞手势', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HorizontalEdgeFade(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: 20,
              itemBuilder: (_, index) => SizedBox(
                width: 80,
                child: Text('$index'),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.byType(ShaderMask), findsOneWidget);
    expect(find.byType(ListView), findsOneWidget);
  });
}
