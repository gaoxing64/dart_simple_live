import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/models/db/history.dart';
import 'package:simple_live_app/modules/follow_user/follow_info_setting/follow_info_controller.dart';
import 'package:simple_live_app/modules/follow_user/follow_info_setting/follow_info_page.dart';
import 'package:simple_live_app/modules/follow_user/follow_info_setting/watch_heatmap.dart';

import 'support/prism_test_app.dart';

class _FakeFollowInfoController extends FollowInfoController {
  _FakeFollowInfoController({
    bool followed = false,
    History? history,
    List<int> years = const [2027, 2026],
    int initialYear = 2027,
  }) {
    followUser.value = FollowUser(
      id: 'huya_123',
      roomId: '123',
      siteId: 'huya',
      userName: '测试主播',
      face: '',
      addTime: DateTime(2026, 1, 1),
    );
    isFollowed.value = followed;
    watchHistory.value = history;
    watchYears.assignAll(years);
    selectedWatchYear.value = initialYear;
  }

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  void onClose() {}
}

void main() {
  testWidgets('未关注主播详情不展示观看时长热力图', (tester) async {
    Get.testMode = true;
    Get.reset();
    Get.put<FollowInfoController>(_FakeFollowInfoController(followed: false));
    addTearDown(() => Get.reset());

    await tester.pumpWidget(
      wrapPrismTestApp(const FollowInfoPage()),
    );
    await tester.pump();

    expect(
      find.text('关注该主播后，才能设置分组、备注，并在主播迁移平台时保留观看记录。'),
      findsOneWidget,
    );
    expect(find.text('观看历史'), findsNothing);
    expect(find.byType(WatchHeatmap), findsNothing);
  });

  testWidgets('切换年份 Dropdown 立即刷新统计与热力图，无需切换下方分组', (tester) async {
    Get.testMode = true;
    Get.reset();
    final history = History(
      id: 'huya_123',
      roomId: '123',
      siteId: 'huya',
      userName: '测试主播',
      face: '',
      updateTime: DateTime(2027, 1, 2, 21),
      watchDuration: '02:00:00',
      dailyWatchSeconds: {
        '2027-01-02': 3600,
        '2026-12-24': 1800,
        '2026-12-31': 1800,
      },
      dailyWatchSessions: {
        '2027-01-02': [20 * 3600, 21 * 3600],
      },
    );
    Get.put<FollowInfoController>(_FakeFollowInfoController(
      followed: true,
      history: history,
      years: const [2027, 2026],
      initialYear: 2027,
    ));
    addTearDown(() => Get.reset());

    await tester.pumpWidget(
      wrapPrismTestApp(const FollowInfoPage()),
    );
    await tester.pumpAndSettle();

    expect(find.text('2027 年观看'), findsOneWidget);
    expect(find.text('1 天'), findsOneWidget);
    expect(find.byKey(const ValueKey('watch-day-2027-01-02')), findsOneWidget);
    // 确认已移除软件内版本说明提示。
    expect(find.textContaining('升级前的累计时长'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('watch-year-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2026 年'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('2026 年观看'), findsOneWidget);
    expect(find.text('2 天'), findsOneWidget);
    expect(find.byKey(const ValueKey('watch-day-2026-12-24')), findsOneWidget);
  });

  testWidgets('点击热力图日期或最近观看行可查看具体观看时段并返回', (tester) async {
    Get.testMode = true;
    Get.reset();
    final history = History(
      id: 'huya_123',
      roomId: '123',
      siteId: 'huya',
      userName: '测试主播',
      face: '',
      updateTime: DateTime(2027, 1, 2, 21),
      watchDuration: '02:00:00',
      dailyWatchSeconds: {
        '2027-01-02': 3600,
        '2026-12-24': 1800,
      },
      dailyWatchSessions: {
        '2027-01-02': [20 * 3600 + 15 * 60, 21 * 3600],
      },
    );
    Get.put<FollowInfoController>(_FakeFollowInfoController(
      followed: true,
      history: history,
      years: const [2027, 2026],
      initialYear: 2027,
    ));
    addTearDown(() => Get.reset());

    await tester.pumpWidget(
      wrapPrismTestApp(const FollowInfoPage()),
    );
    await tester.pumpAndSettle();

    // 默认显示最近观看
    expect(find.text('最近观看'), findsOneWidget);

    // 点击今天的有记录格子 → 展示时间段与 24 小时轴
    await tester.ensureVisible(find.byKey(const ValueKey('watch-day-2027-01-02')));
    await tester.tap(find.byKey(const ValueKey('watch-day-2027-01-02')));
    await tester.pumpAndSettle();

    expect(find.text('20:15 – 21:00'), findsOneWidget);
    expect(find.text('00:00'), findsOneWidget);
    expect(find.text('24:00'), findsOneWidget);
    expect(find.textContaining('早于时段记录'), findsNothing);

    // 点击返回最近观看
    await tester.ensureVisible(find.byKey(const ValueKey('watch-detail-back')));
    await tester.tap(find.byKey(const ValueKey('watch-detail-back')));
    await tester.pumpAndSettle();
    expect(find.text('最近观看'), findsOneWidget);

    // 点击最近观看中的 2026-12-24 行 → 自动切到 2026 年并展示当天总时长（无时段版本说明）
    await tester.ensureVisible(find.byKey(const ValueKey('recent-watch-2026-12-24')));
    await tester.tap(find.byKey(const ValueKey('recent-watch-2026-12-24')));
    await tester.pumpAndSettle();

    expect(find.text('2026 年观看'), findsOneWidget);
    expect(find.text('当日共观看 30 分钟'), findsOneWidget);
    expect(find.textContaining('早于时段记录'), findsNothing);
  });
}
