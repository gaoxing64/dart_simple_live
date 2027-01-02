import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/prism/app_glyphs.dart';
import 'package:simple_live_app/widgets/desktop_refresh_button.dart';
import 'package:simple_live_app/widgets/prism_expanding_search_bar.dart';
import 'package:simple_live_app/widgets/prism_glass_motion.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/skeleton.dart';

Widget _wrapWithPrism(Widget child, {LiquidGlassQuality? glassQuality}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF3478F6),
    brightness: Brightness.dark,
  );
  return PrismApp(
    theme: ThemeData(
      colorScheme: scheme,
      brightness: Brightness.dark,
    ),
    home: LiquidGlassScope(
      enabled: glassQuality != null,
      quality: glassQuality ?? LiquidGlassQuality.standard,
      child: Surface(
        color: SurfaceLevel.page.colorOf(scheme),
        child: Center(child: child),
      ),
    ),
  );
}

void main() {
  for (final tier in <LiquidGlassQuality?>[null, LiquidGlassQuality.standard, LiquidGlassQuality.ultra]) {
    final label = tier?.name ?? 'solid';

    testWidgets('PrismBarIconButton supports ElasticPress + ElasticHover + tap ($label)', (tester) async {
      var tapped = 0;
      await tester.pumpWidget(
        _wrapWithPrism(
          PrismBarIconButton(
            tooltip: '刷新',
            onPressed: () => tapped++,
            icon: const GlyphIcon(AppGlyphs.refresh, size: 20),
          ),
          glassQuality: tier,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ElasticPress), findsOneWidget);
      expect(find.byType(ElasticHover), findsOneWidget);

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(tester.getCenter(find.byType(PrismBarIconButton)));
      await tester.pump(const Duration(milliseconds: 120));

      await tester.tap(find.byType(PrismBarIconButton));
      await tester.pumpAndSettle();
      expect(tapped, 1);
    });

    testWidgets('PrismExpandingSearchBar & PrismGooCircleButton include ElasticHover ($label)', (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrapWithPrism(
          SizedBox(
            width: 360,
            child: PrismExpandingSearchBar(
              expanded: false,
              controller: controller,
              onOpen: () {},
              onClose: () {},
              collapsedTrailingActions: [
                TonalButtonGroup(
                  size: TonalButtonSize.bar,
                  children: [
                    IconButton(onPressed: () {}, icon: const GlyphIcon(Glyphs.search, size: 20)),
                    IconButton(onPressed: () {}, icon: const GlyphIcon(Glyphs.more, size: 20)),
                  ],
                ),
              ],
            ),
          ),
          glassQuality: tier,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ElasticPress), findsWidgets);
      expect(find.byType(ElasticHover), findsWidgets);
      expect(find.byType(TonalButtonGroup), findsOneWidget);

      await tester.pumpWidget(
        _wrapWithPrism(
          PrismGooCircleButton(
            onPressed: () {},
            icon: const GlyphIcon(Glyphs.more, size: 20),
          ),
          glassQuality: tier,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ElasticPress), findsOneWidget);
      expect(find.byType(ElasticHover), findsOneWidget);
    });

    testWidgets('DesktopRefreshButton swaps icon via PrismGlassSwapIcon ($label)', (tester) async {
      await tester.pumpWidget(
        _wrapWithPrism(
          DesktopRefreshButton(refreshing: false, onPressed: () {}),
          glassQuality: tier,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ElasticPress), findsOneWidget);
      expect(find.byType(ElasticHover), findsOneWidget);
      expect(find.byType(PrismGlassSwapIcon), findsOneWidget);
      expect(find.byType(ActivityIndicator), findsNothing);

      await tester.pumpWidget(
        _wrapWithPrism(
          DesktopRefreshButton(refreshing: true, onPressed: () {}),
          glassQuality: tier,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(ActivityIndicator), findsOneWidget);
    });

    testWidgets('PrismGlassArrival & PrismGlassRefreshPulse animate cleanly ($label)', (tester) async {
      await tester.pumpWidget(
        _wrapWithPrism(
          const PrismGlassRefreshPulse(
            pulseKey: 0,
            child: PrismGlassArrival(
              transitionToken: 0,
              highlight: true,
              child: Text('主播 A'),
            ),
          ),
          glassQuality: tier,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('主播 A'), findsOneWidget);

      await tester.pumpWidget(
        _wrapWithPrism(
          const PrismGlassRefreshPulse(
            pulseKey: 1,
            child: PrismGlassArrival(
              transitionToken: 1,
              highlight: true,
              child: Text('主播 A'),
            ),
          ),
          glassQuality: tier,
        ),
      );
      await tester.pump(const Duration(milliseconds: 80));
      await tester.pumpAndSettle();
      expect(find.text('主播 A'), findsOneWidget);
    });
  }

  testWidgets('LiveRoomCardSkeleton & ListRowSkeleton use prism_ui SkeletonPill', (tester) async {
    await tester.pumpWidget(
      _wrapWithPrism(
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 220, child: LiveRoomCardSkeleton()),
            SizedBox(height: 12),
            SizedBox(width: 320, child: ListRowSkeleton()),
          ],
        ),
        glassQuality: LiquidGlassQuality.standard,
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(SkeletonPill), findsNWidgets(5));
    expect(find.byType(SkeletonBox), findsOneWidget);
  });

  test('PrismBlurBudget caps concurrent blurs and releases cleanly', () {
    final before = PrismBlurBudget.active;
    var acquired = 0;
    for (var i = 0; i < PrismBlurBudget.maxConcurrent + 4; i++) {
      if (PrismBlurBudget.tryAcquire()) {
        acquired++;
      }
    }
    expect(acquired, PrismBlurBudget.maxConcurrent - before);
    expect(PrismBlurBudget.tryAcquire(), isFalse);
    for (var i = 0; i < acquired; i++) {
      PrismBlurBudget.release();
    }
    expect(PrismBlurBudget.active, before);
  });

  testWidgets('PrismPageScaffold renders LoadingBar and PrismBarIconButton back button', (tester) async {
    await tester.pumpWidget(
      PrismApp(
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3478F6)),
          brightness: Brightness.light,
        ),
        home: Builder(
          builder: (context) => PrismPageScaffold(
            title: '首页',
            body: Center(
              child: FilledButton(
                onPressed: () {
                  Navigator.of(context).push(
                    PageRouteBuilder<void>(
                      pageBuilder: (_, __, ___) => const PrismPageScaffold(
                        title: '二级页',
                        loading: true,
                        body: SizedBox.shrink(),
                      ),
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
    await tester.pumpAndSettle();

    await tester.tap(find.text('打开'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('二级页'), findsOneWidget);
    expect(find.byType(PrismBarIconButton), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is LoadingBar && w.active),
      findsOneWidget,
    );
  });
}
