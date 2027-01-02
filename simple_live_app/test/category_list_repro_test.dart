import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/category/category_list_controller.dart';
import 'package:simple_live_app/modules/category/category_list_view.dart';

void main() {
  testWidgets('CategoryListView renders small and expandable categories and toggles expand/collapse', (tester) async {
    final site = Sites.allSites.values.first;
    final ctrl = CategoryListController(site);
    ctrl.list.assignAll([
      AppLiveCategory(
        id: 'c1',
        name: '颜值',
        children: [
          LiveSubCategory(id: 's1', name: '子分类1', parentId: 'c1', pic: ''),
        ],
      ),
      AppLiveCategory(
        id: 'c2',
        name: '网游竞技',
        children: [
          for (var i = 1; i <= 20; i++)
            LiveSubCategory(id: 'g$i', name: '游戏$i', parentId: 'c2', pic: ''),
        ],
      ),
    ]);
    Get.put<CategoryListController>(ctrl, tag: site.id);
    addTearDown(() => Get.delete<CategoryListController>(tag: site.id, force: true));

    await tester.pumpWidget(
      PrismApp(
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3478F6)),
          brightness: Brightness.light,
        ),
        home: SizedBox(
          width: 900,
          height: 800,
          child: CategoryListView(site.id),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('颜值'), findsOneWidget);
    expect(find.text('子分类1'), findsOneWidget);
    expect(find.text('网游竞技'), findsOneWidget);
    expect(find.text('游戏1'), findsOneWidget);
    expect(find.text('游戏20'), findsNothing);
    expect(find.text('展开全部'), findsOneWidget);

    await tester.tap(find.text('展开全部'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    expect(find.text('游戏20'), findsOneWidget);
    expect(find.text('收起'), findsOneWidget);

    await tester.tap(find.text('收起'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    expect(find.text('游戏20'), findsNothing);
    expect(find.text('展开全部'), findsOneWidget);
  });
}
