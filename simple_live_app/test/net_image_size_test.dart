// 回归测试：图片加载中/失败时 NetImage 保持封面尺寸（卡片高度不塌陷），
// 并使用静谧占位盒或柔和失败图标。
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/widgets/net_image.dart';

void main() {
  testWidgets('NetImage 加载中或失败时保持封面高度不塌陷', (tester) async {
    tester.view.physicalSize = const Size(400 * 3, 800 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(GetMaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 200,
            child: NetImage(
              'https://example.com/not-exist.png',
              height: 110,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          ),
        ),
      ),
    ));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    final box = tester.renderObject<RenderBox>(
      find.byType(NetImage),
    );
    expect(box.size.height, 110, reason: '封面区域应保持 110 高');
    final hasBrokenIcon = find.byIcon(Icons.broken_image_outlined).evaluate().isNotEmpty;
    final hasPlaceholderContainer = find
        .descendant(
          of: find.byType(NetImage),
          matching: find.byType(Container),
        )
        .evaluate()
        .isNotEmpty;
    expect(
      hasBrokenIcon || hasPlaceholderContainer,
      isTrue,
      reason: '加载中应渲染静谧色调占位盒，失败时应渲染柔和失败图标且不改变封面尺寸',
    );
  });
}
