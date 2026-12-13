import 'package:simple_live_app/models/db/history.dart';

/// 观看记录分组的时间粒度。
///
/// - [day]：近 7 天内（及异常未来时间）按自然日独立分组，组内卡片只显示 `HH:mm`。
/// - [month]：7 天前按自然月归组，避免久远零散记录在多列网格下碎片化，
///   组内卡片保留 `M月d日 HH:mm`。
enum HistoryGroupGranularity {
  day,
  month,
}

/// 一个按日期或月份归类的观看记录分组。
class HistoryDateGroup {
  const HistoryDateGroup({
    required this.key,
    required this.title,
    required this.chipLabel,
    required this.granularity,
    required this.items,
    this.subtitle,
    this.isToday = false,
  });

  /// 稳定分组标识，如 `day_2026-12-07`、`month_2026-11`。
  final String key;

  /// 段头主标题，如 `今天`、`昨天`、`前天`、`12月4日`、`11月`、`2025年12月`。
  final String title;

  /// 段头副标题（具体日期与星期，或单星期）；按月归组时为 null。
  final String? subtitle;

  /// 顶部日期快捷跳转胶囊的紧凑文案。
  final String chipLabel;

  /// 是否为「今天」，用于段头主色强调。
  final bool isToday;

  /// 当前分组的时间粒度，决定组内卡片时间文案格式。
  final HistoryGroupGranularity granularity;

  /// 本组下的观看记录（保持输入顺序，最新在前）。
  final List<History> items;

  int get count => items.length;
}

const List<String> _kChineseWeekdays = <String>[
  '周一',
  '周二',
  '周三',
  '周四',
  '周五',
  '周六',
  '周日',
];

String _pad2(int value) => value.toString().padLeft(2, '0');

String _weekdayLabel(DateTime date) => _kChineseWeekdays[date.weekday - 1];

/// 按本地自然日与自然月将观看记录分组。
///
/// - `dayDiff == 0`：今天
/// - `dayDiff == 1`：昨天
/// - `dayDiff == 2`：前天
/// - `3 <= dayDiff < dailyThresholdDays`：按自然日分组（同年 `M月d日`，跨年 `yyyy年M月d日`）
/// - `dayDiff >= dailyThresholdDays`：按自然月分组（同年 `M月`，跨年 `yyyy年M月`）
/// - `dayDiff < 0`（设备时间回拨或远端同步的未来时间戳）：按自然日独立分组，不误归入「今天」
List<HistoryDateGroup> groupHistoriesByDate(
  List<History> histories, {
  DateTime? now,
  int dailyThresholdDays = 7,
}) {
  if (histories.isEmpty) {
    return const <HistoryDateGroup>[];
  }

  final localNow = (now ?? DateTime.now()).toLocal();
  final todayUtc = DateTime.utc(localNow.year, localNow.month, localNow.day);

  final builders = <String, _GroupBuilder>{};
  for (final item in histories) {
    final localTime = item.updateTime.toLocal();
    final itemDayUtc = DateTime.utc(localTime.year, localTime.month, localTime.day);
    final dayDiff = todayUtc.difference(itemDayUtc).inDays;
    final sameYear = localTime.year == localNow.year;
    final weekday = _weekdayLabel(localTime);
    final shortDate = '${localTime.month}月${localTime.day}日';

    late final String key;
    late final String title;
    String? subtitle;
    late final String chipLabel;
    var isToday = false;
    late final HistoryGroupGranularity granularity;

    if (dayDiff >= dailyThresholdDays) {
      key = 'month_${localTime.year}-${_pad2(localTime.month)}';
      title = sameYear ? '${localTime.month}月' : '${localTime.year}年${localTime.month}月';
      chipLabel = title;
      granularity = HistoryGroupGranularity.month;
    } else {
      key = 'day_${localTime.year}-${_pad2(localTime.month)}-${_pad2(localTime.day)}';
      granularity = HistoryGroupGranularity.day;
      if (dayDiff == 0) {
        title = '今天';
        subtitle = '$shortDate $weekday';
        chipLabel = '今天';
        isToday = true;
      } else if (dayDiff == 1) {
        title = '昨天';
        subtitle = '$shortDate $weekday';
        chipLabel = '昨天';
      } else if (dayDiff == 2) {
        title = '前天';
        subtitle = '$shortDate $weekday';
        chipLabel = '前天';
      } else {
        title = sameYear ? shortDate : '${localTime.year}年$shortDate';
        subtitle = weekday;
        chipLabel = title;
      }
    }

    builders
        .putIfAbsent(
          key,
          () => _GroupBuilder(
            key: key,
            title: title,
            subtitle: subtitle,
            chipLabel: chipLabel,
            isToday: isToday,
            granularity: granularity,
          ),
        )
        .items
        .add(item);
  }

  return builders.values.map((builder) => builder.build()).toList(growable: false);
}

/// 卡片右下角的时间文案：按日分组内去重日期前缀仅显示 `HH:mm`，按月分组保留 `M月d日 HH:mm`。
String formatHistoryCardTime(
  DateTime updateTime,
  HistoryGroupGranularity granularity,
) {
  final local = updateTime.toLocal();
  final hhmm = '${_pad2(local.hour)}:${_pad2(local.minute)}';
  return switch (granularity) {
    HistoryGroupGranularity.day => hhmm,
    HistoryGroupGranularity.month => '${local.month}月${local.day}日 $hhmm',
  };
}

/// 根据固定段头高度与网格几何参数，计算每个非空日期分组在滚动视图中的起始偏移量。
///
/// 与 `PageGridView` 分段布局严格对齐：
/// - 首段前有 [topPadding]；
/// - 相邻两段之间隔着 [sectionSpacing]；
/// - 每段高度 = [headerHeight] + 网格行高与行距总和。
List<double> computeHistorySectionOffsets({
  required List<HistoryDateGroup> groups,
  required int crossAxisCount,
  required double itemExtent,
  required double headerHeight,
  required double itemMainAxisSpacing,
  required double sectionSpacing,
  double topPadding = 0,
}) {
  if (groups.isEmpty) {
    return const <double>[];
  }
  final effectiveColumns = crossAxisCount < 1 ? 1 : crossAxisCount;
  final offsets = <double>[];
  var cursor = topPadding;

  for (var i = 0; i < groups.length; i++) {
    if (i > 0) {
      cursor += sectionSpacing;
    }
    offsets.add(cursor);

    final count = groups[i].count;
    final rows = count <= 0 ? 0 : (count + effectiveColumns - 1) ~/ effectiveColumns;
    final gridHeight = rows <= 0 ? 0.0 : rows * itemExtent + (rows - 1) * itemMainAxisSpacing;
    cursor += headerHeight + gridHeight;
  }

  return offsets;
}

/// 根据当前滚动位置 [scrollOffset] 反推处于视口顶部的分组索引。
int resolveActiveHistoryGroupIndex(
  double scrollOffset,
  List<double> sectionOffsets, {
  double tolerance = 1.0,
}) {
  if (sectionOffsets.isEmpty) {
    return -1;
  }
  final probe = scrollOffset + tolerance;
  for (var i = sectionOffsets.length - 1; i >= 0; i--) {
    if (probe >= sectionOffsets[i]) {
      return i;
    }
  }
  return 0;
}

class _GroupBuilder {
  _GroupBuilder({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.chipLabel,
    required this.isToday,
    required this.granularity,
  });

  final String key;
  final String title;
  final String? subtitle;
  final String chipLabel;
  final bool isToday;
  final HistoryGroupGranularity granularity;
  final List<History> items = <History>[];

  HistoryDateGroup build() {
    return HistoryDateGroup(
      key: key,
      title: title,
      subtitle: subtitle,
      chipLabel: chipLabel,
      isToday: isToday,
      granularity: granularity,
      items: List<History>.unmodifiable(items),
    );
  }
}
