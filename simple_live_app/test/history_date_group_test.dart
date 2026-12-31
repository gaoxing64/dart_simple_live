import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/models/db/history.dart';
import 'package:simple_live_app/modules/mine/history/history_date_group.dart';

History _record(String id, DateTime time) => History(
      id: id,
      roomId: id,
      siteId: 'douyin',
      userName: '主播_$id',
      face: '',
      updateTime: time,
    );

void main() {
  // 2026-12-07 是周一
  final now = DateTime(2026, 12, 7, 20, 30);

  group('groupHistoriesByDate', () {
    test('空列表返回空分组', () {
      expect(groupHistoriesByDate(const <History>[], now: now), isEmpty);
    });

    test('按今天 / 昨天 / 前天 / 近7天按日 / 7天前按月分段，并保持各段内部倒序', () {
      final records = <History>[
        _record('t1', DateTime(2026, 12, 7, 18, 37)),
        _record('t2', DateTime(2026, 12, 7, 5, 4)),
        _record('y1', DateTime(2026, 12, 6, 23, 50)),
        _record('d2', DateTime(2026, 12, 5, 19, 10)),
        _record('d5', DateTime(2026, 12, 2, 14, 0)),
        // 恰好 7 天前（2026-11-30）归入按月分组
        _record('m11a', DateTime(2026, 11, 30, 21, 5)),
        _record('m11b', DateTime(2026, 11, 12, 9, 8)),
        // 跨年按月分组
        _record('m2025', DateTime(2025, 12, 20, 22, 15)),
      ];

      final groups = groupHistoriesByDate(records, now: now);
      expect(groups.length, 6);

      expect(groups[0].key, 'day_2026-12-07');
      expect(groups[0].title, '今天');
      expect(groups[0].subtitle, '12月7日 星期一');
      expect(groups[0].chipLabel, '今天');
      expect(groups[0].isToday, isTrue);
      expect(groups[0].granularity, HistoryGroupGranularity.day);
      expect(groups[0].items.map((e) => e.id), ['t1', 't2']);

      expect(groups[1].key, 'day_2026-12-06');
      expect(groups[1].title, '昨天');
      expect(groups[1].subtitle, '12月6日 星期日');
      expect(groups[1].isToday, isFalse);
      expect(groups[1].granularity, HistoryGroupGranularity.day);
      expect(groups[1].items.map((e) => e.id), ['y1']);

      expect(groups[2].key, 'day_2026-12-05');
      expect(groups[2].title, '前天');
      expect(groups[2].subtitle, '12月5日 星期六');
      expect(groups[2].granularity, HistoryGroupGranularity.day);

      expect(groups[3].key, 'day_2026-12-02');
      expect(groups[3].title, '12月2日');
      expect(groups[3].subtitle, '星期三');
      expect(groups[3].granularity, HistoryGroupGranularity.day);

      expect(groups[4].key, 'month_2026-11');
      expect(groups[4].title, '11月');
      expect(groups[4].subtitle, isNull);
      expect(groups[4].granularity, HistoryGroupGranularity.month);
      expect(groups[4].items.map((e) => e.id), ['m11a', 'm11b']);

      expect(groups[5].key, 'month_2025-12');
      expect(groups[5].title, '2025年12月');
      expect(groups[5].subtitle, isNull);
      expect(groups[5].granularity, HistoryGroupGranularity.month);
      expect(groups[5].items.map((e) => e.id), ['m2025']);
    });

    test('跨年近 7 天内具体日期显示完整年份', () {
      final newYearNow = DateTime(2027, 1, 2, 10, 0);
      final records = <History>[
        _record('prev_year_day', DateTime(2026, 12, 29, 20, 0)),
      ];

      final groups = groupHistoriesByDate(records, now: newYearNow);
      expect(groups.length, 1);
      expect(groups.first.title, '2026年12月29日');
      expect(groups.first.subtitle, '星期二');
      expect(groups.first.granularity, HistoryGroupGranularity.day);
    });

    test('未来时间戳独立按日分组，不误归入今天', () {
      final records = <History>[
        _record('future', DateTime(2026, 12, 8, 9, 0)),
        _record('today', DateTime(2026, 12, 7, 12, 0)),
      ];

      final groups = groupHistoriesByDate(records, now: now);
      expect(groups.length, 2);
      expect(groups[0].key, 'day_2026-12-08');
      expect(groups[0].title, '12月8日');
      expect(groups[0].isToday, isFalse);
      expect(groups[1].title, '今天');
      expect(groups[1].isToday, isTrue);
    });
  });

  group('formatHistoryCardTime', () {
    test('按日分组仅显示补零后的 HH:mm，按月分组补充 M月d日', () {
      final time = DateTime(2026, 11, 8, 5, 4);
      expect(
        formatHistoryCardTime(time, HistoryGroupGranularity.day),
        '05:04',
      );
      expect(
        formatHistoryCardTime(time, HistoryGroupGranularity.month),
        '11月8日 05:04',
      );
    });
  });

  group('section offsets & active index', () {
    test('多列网格下精确计算每段偏移量并正确反推当前激活分组', () {
      final groups = groupHistoriesByDate(
        <History>[
          // 今天 4 条 -> 3 列下占 2 行 (76*2 + 8 = 160)
          _record('t1', DateTime(2026, 12, 7, 18, 0)),
          _record('t2', DateTime(2026, 12, 7, 17, 0)),
          _record('t3', DateTime(2026, 12, 7, 16, 0)),
          _record('t4', DateTime(2026, 12, 7, 15, 0)),
          // 昨天 2 条 -> 3 列下占 1 行 (76)
          _record('y1', DateTime(2026, 12, 6, 20, 0)),
          _record('y2', DateTime(2026, 12, 6, 19, 0)),
          // 11 月 1 条 -> 占 1 行 (76)
          _record('m1', DateTime(2026, 11, 20, 12, 0)),
        ],
        now: now,
      );

      final offsets = computeHistorySectionOffsets(
        groups: groups,
        crossAxisCount: 3,
        itemExtent: 76,
        headerHeight: 44,
        itemMainAxisSpacing: 8,
        sectionSpacing: 16,
        topPadding: 8,
      );

      // 段 0: 8
      // 段 1: 8 + 44 + (2*76 + 8) + 16 = 228
      // 段 2: 228 + 44 + 76 + 16 = 364
      expect(offsets, <double>[8, 228, 364]);

      expect(resolveActiveHistoryGroupIndex(0, offsets), 0);
      expect(resolveActiveHistoryGroupIndex(220, offsets), 0);
      expect(resolveActiveHistoryGroupIndex(228, offsets), 1);
      expect(resolveActiveHistoryGroupIndex(363.5, offsets), 2);
      expect(resolveActiveHistoryGroupIndex(500, offsets), 2);
      expect(resolveActiveHistoryGroupIndex(0, const <double>[]), -1);
    });
  });
}
