import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/widgets/spring_bottom_sheet.dart';

void main() {
  testWidgets('小面板可打开并向下拖动关闭', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () {
                  showSpringBottomSheet<void>(
                    context: context,
                    builder: (_) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('面板内容'),
                    ),
                  );
                },
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.text('面板内容'), findsOneWidget);
    expect(find.byType(SheetContainer), findsOneWidget);

    await tester.drag(find.byType(SheetContainer), const Offset(0, 320));
    await tester.pumpAndSettle();
    expect(find.text('面板内容'), findsNothing);
  });
}
