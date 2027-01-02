import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/modules/follow_user/follow_info_setting/watch_year_selector.dart';
import 'support/prism_test_app.dart';

void main() {
  testWidgets('年份选择使用 Prism 原生 PopupMenu Dropdown 并可切换', (tester) async {
    int? selected;
    await tester.pumpWidget(
      wrapPrismTestApp(Center(
        child: WatchYearSelector(
          years: const [2027, 2026, 2025],
          value: 2027,
          onChanged: (value) => selected = value,
        ),
      )),
    );

    expect(find.byKey(const ValueKey('watch-year-menu')), findsOneWidget);
    expect(find.text('2027 年'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('watch-year-menu')));
    await tester.pumpAndSettle();

    expect(find.byType(PopupMenu), findsOneWidget);
    expect(find.text('2026 年'), findsOneWidget);
    expect(find.text('2025 年'), findsOneWidget);

    await tester.tap(find.text('2026 年'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 600));
    expect(selected, 2026);
  });
}
