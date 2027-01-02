import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/models/db/history.dart';
import 'package:simple_live_app/modules/mine/history/history_controller.dart';
import 'package:simple_live_app/modules/mine/history/history_page.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/history_service.dart';
import 'package:simple_live_app/services/local_storage_service.dart';

class _FakeHistoryDBService extends DBService {
  final Map<String, History> store = <String, History>{};

  @override
  List<History> getHistories() {
    final list = store.values.toList();
    list.sort((a, b) => b.updateTime.compareTo(a.updateTime));
    return list;
  }

  @override
  Future<void> delHistory(String id) async {
    store.remove(id);
  }

  @override
  Future<void> delHistories(Iterable<String> ids) async {
    for (final id in ids) {
      store.remove(id);
    }
  }
}

class _MemoryLocalStorage extends LocalStorageService {
  final Map<dynamic, dynamic> values = <dynamic, dynamic>{};

  @override
  T getValue<T>(dynamic key, T defaultValue) {
    return values[key] as T? ?? defaultValue;
  }

  @override
  Future setValue<T>(dynamic key, T value) async {
    values[key] = value;
  }
}

History _history({
  required String id,
  required String name,
  required DateTime time,
  String siteId = 'douyin',
}) {
  return History(
    id: id,
    roomId: id,
    siteId: siteId,
    userName: name,
    face: '',
    updateTime: time,
  );
}

void main() {
  final fixedNow = DateTime(2026, 12, 7, 20, 30);
  late _FakeHistoryDBService db;
  late HistoryController controller;

  Widget buildApp() {
    return PrismApp(
      theme: AppTheme.light(),
      home: const HistoryPage(firstRefresh: false),
    );
  }

  setUp(() {
    Get.testMode = true;
    Get.reset();
    db = _FakeHistoryDBService();
    Get.put<DBService>(db);
    Get.put(HistoryService());
    controller = Get.put(HistoryController(nowProvider: () => fixedNow));
  });

  tearDown(Get.reset);

  testWidgets('按日期分段渲染吸顶段头与去重后的卡片时间', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final items = <History>[
      _history(id: 't1', name: '今天主播A', time: DateTime(2026, 12, 7, 18, 37)),
      _history(id: 't2', name: '今天主播B', time: DateTime(2026, 12, 7, 5, 4)),
      _history(id: 'y1', name: '昨天主播C', time: DateTime(2026, 12, 6, 23, 50)),
      _history(id: 'm1', name: '上月主播D', time: DateTime(2026, 11, 20, 21, 5)),
    ];
    for (final item in items) {
      db.store[item.id] = item;
    }
    controller.list.assignAll(items);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    // 段头标题、副标题与条数
    expect(find.text('今天'), findsAtLeastNWidgets(2)); // 跳转胶囊 + 段头
    expect(find.text('12月7日 星期一'), findsOneWidget);
    expect(find.text('2 条'), findsOneWidget);
    expect(find.text('昨天'), findsAtLeastNWidgets(2));
    expect(find.text('12月6日 星期日'), findsOneWidget);
    expect(find.text('11月'), findsAtLeastNWidgets(2));

    // 按日分组卡片去重日期前缀，按月分组保留月日
    expect(find.text('18:37'), findsOneWidget);
    expect(find.text('05:04'), findsOneWidget);
    expect(find.text('23:50'), findsOneWidget);
    expect(find.text('今天 18:37'), findsNothing);
    expect(find.text('昨天 23:50'), findsNothing);
    expect(find.text('11月20日 21:05'), findsOneWidget);
  });

  testWidgets('只有一个分组时不展示顶部日期快捷跳转栏', (tester) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final item = _history(id: 'only', name: '唯一主播', time: DateTime(2026, 12, 7, 14, 0));
    db.store[item.id] = item;
    controller.list.assignAll([item]);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    // 只有段头里的一个「今天」，没有跳转胶囊重复出现
    expect(find.text('今天'), findsOneWidget);
    expect(find.text('14:00'), findsOneWidget);
  });

  testWidgets('首次进入观看记录会演示一次滑删操作', (tester) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final storage = _MemoryLocalStorage();
    Get.put<LocalStorageService>(storage);
    final item = _history(
      id: 'hint',
      name: '滑删提示主播',
      time: DateTime(2026, 12, 7, 14, 0),
    );
    db.store[item.id] = item;
    controller.list.assignAll([item]);

    await tester.pumpWidget(buildApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.text('删除'), findsOneWidget);
    await tester.pump();
    expect(
      storage.values[LocalStorageService.kHistorySwipeHintShown],
      isTrue,
    );

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  });

  testWidgets('点击顶部日期胶囊会平滑滚向对应分段并更新高亮', (tester) async {
    tester.view.physicalSize = const Size(420, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final items = <History>[
      for (var i = 0; i < 10; i++)
        _history(
          id: 'today_$i',
          name: '今天主播$i',
          time: DateTime(2026, 12, 7, 18, 50 - i),
        ),
      _history(
        id: 'yesterday_0',
        name: '昨天目标主播',
        time: DateTime(2026, 12, 6, 20, 0),
      ),
    ];
    for (final item in items) {
      db.store[item.id] = item;
    }
    controller.list.assignAll(items);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(controller.scrollController.offset, 0);

    // 点击顶部快捷跳转栏里的「昨天」胶囊
    await tester.tap(find.text('昨天').first);
    await tester.pumpAndSettle();

    expect(controller.activeGroupKey.value, 'day_2026-12-06');
    expect(controller.scrollController.offset, greaterThan(0));
    expect(find.text('昨天目标主播'), findsOneWidget);
  });

  testWidgets('按组删除确认后仅清除该时段记录，其余分组保留', (tester) async {
    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final items = <History>[
      _history(id: 't1', name: '今天主播1', time: DateTime(2026, 12, 7, 18, 0)),
      _history(id: 't2', name: '今天主播2', time: DateTime(2026, 12, 7, 17, 0)),
      _history(id: 'y1', name: '昨天主播1', time: DateTime(2026, 12, 6, 20, 0)),
    ];
    for (final item in items) {
      db.store[item.id] = item;
    }
    controller.list.assignAll(items);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('history-group-delete-day_2026-12-07')));
    await tester.pumpAndSettle();

    expect(find.text('删除该时段记录'), findsOneWidget);
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(find.text('今天主播1'), findsNothing);
    expect(find.text('今天主播2'), findsNothing);
    expect(find.text('昨天主播1'), findsOneWidget);
    expect(db.store.keys, ['y1']);
  });

  testWidgets('未知平台 siteId 兜底渲染不崩溃，空态下清空按钮禁用', (tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final unknown = _history(
      id: 'u1',
      name: '未知站主播',
      time: DateTime(2026, 12, 7, 10, 15),
      siteId: 'unknown_site',
    );
    db.store[unknown.id] = unknown;
    controller.list.assignAll([unknown]);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.text('未知站主播'), findsOneWidget);
    expect(find.text('unknown_site'), findsOneWidget);

    await controller.removeItem(unknown);
    await tester.pumpAndSettle();

    expect(controller.pageEmpty.value, isTrue);
    final clearButton = tester.widget<TextButton>(
      find.ancestor(of: find.text('清空'), matching: find.byType(TextButton)),
    );
    expect(clearButton.onPressed, isNull);
  });

  testWidgets(
    '桌面端只渲染一个滚动条，不与 EasyRefresh 内置滚动条重叠',
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final items = <History>[
        for (var i = 0; i < 12; i++)
          _history(
            id: 'today_$i',
            name: '主播$i',
            time: DateTime(2026, 12, 7, 18, 50 - i),
          ),
        _history(
          id: 'yesterday_0',
          name: '昨天主播',
          time: DateTime(2026, 12, 6, 20, 0),
        ),
      ];
      for (final item in items) {
        db.store[item.id] = item;
      }
      controller.list.assignAll(items);

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(
        find.byWidgetPredicate((widget) => widget is RawScrollbar),
        findsOneWidget,
      );
    },
  );
}
