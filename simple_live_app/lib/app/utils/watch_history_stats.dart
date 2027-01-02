/// 连续/短暂停顿合并阈值：与 `HistoryService` 的 2 分钟自动落盘周期对齐，
/// 避免持续观看被切分成多条相邻碎片，也吸收切线重连的短间隔。
const int kWatchSessionMergeGapSeconds = 120;

const int _secondsPerDay = 86400;

/// 单日内的一段观看时段，按本地零点起算秒数表示（`0 <= startSec < endSec <= 86400`）。
class WatchSession {
  const WatchSession({required this.startSec, required this.endSec});

  final int startSec;
  final int endSec;

  int get durationSeconds => endSec - startSec;

  String get formattedRange => '${_formatClock(startSec)} – ${_formatClock(endSec)}';

  static String _formatClock(int totalSeconds) {
    final clamped = totalSeconds.clamp(0, _secondsPerDay);
    if (clamped == _secondsPerDay) {
      return '24:00';
    }
    final hours = clamped ~/ 3600;
    final minutes = (clamped % 3600) ~/ 60;
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is WatchSession && other.startSec == startSec && other.endSec == endSec);

  @override
  int get hashCode => Object.hash(startSec, endSec);

  @override
  String toString() => 'WatchSession($startSec, $endSec)';
}

String watchDateKey(DateTime date) {
  final localDate = date.toLocal();
  final month = localDate.month.toString().padLeft(2, '0');
  final day = localDate.day.toString().padLeft(2, '0');
  return '${localDate.year}-$month-$day';
}

/// 将截至 [end] 的整秒时长按本地日期拆分，每一天使用真实的本地午夜边界。
Map<String, int> splitWatchSeconds({
  required DateTime end,
  required int seconds,
}) {
  if (seconds <= 0) {
    return {};
  }

  final localEnd = end.toLocal();
  var cursor = localEnd.subtract(Duration(seconds: seconds));
  var remaining = seconds;
  final result = <String, int>{};

  while (remaining > 0) {
    final nextMidnight = DateTime(cursor.year, cursor.month, cursor.day + 1);
    final microsecondsToMidnight = nextMidnight.difference(cursor).inMicroseconds;
    final secondsToMidnight = (microsecondsToMidnight / Duration.microsecondsPerSecond).ceil();
    final currentSeconds = remaining < secondsToMidnight ? remaining : secondsToMidnight;
    final key = watchDateKey(cursor);
    result[key] = (result[key] ?? 0) + currentSeconds;
    remaining -= currentSeconds;
    cursor = cursor.add(Duration(seconds: currentSeconds));
  }
  return result;
}

/// 将截至 [end] 的观看时段按本地午夜拆分，返回扁平偶数组 `[startSec0, endSec0, ...]`。
Map<String, List<int>> splitWatchSessions({
  required DateTime end,
  required int seconds,
}) {
  if (seconds <= 0) {
    return {};
  }

  final localEnd = end.toLocal();
  var cursor = localEnd.subtract(Duration(seconds: seconds));
  var remaining = seconds;
  final result = <String, List<int>>{};

  while (remaining > 0) {
    final dayStart = DateTime(cursor.year, cursor.month, cursor.day);
    final nextMidnight = DateTime(cursor.year, cursor.month, cursor.day + 1);
    final startSec =
        (cursor.difference(dayStart).inMicroseconds ~/ Duration.microsecondsPerSecond).clamp(0, _secondsPerDay - 1);
    final microsecondsToMidnight = nextMidnight.difference(cursor).inMicroseconds;
    final secondsToMidnight = (microsecondsToMidnight / Duration.microsecondsPerSecond).ceil();
    final currentSeconds = remaining < secondsToMidnight ? remaining : secondsToMidnight;
    final endSec = (startSec + currentSeconds).clamp(startSec + 1, _secondsPerDay);
    final key = watchDateKey(cursor);
    result.putIfAbsent(key, () => <int>[]).addAll([startSec, endSec]);
    remaining -= currentSeconds;
    cursor = cursor.add(Duration(seconds: currentSeconds));
  }

  return {
    for (final entry in result.entries) entry.key: normalizeWatchSessionPairs(entry.value),
  };
}

/// 清洗非法区间、按起始秒排序，并合并重叠或间隔 `<= mergeGapSeconds` 的相邻时段。
List<int> normalizeWatchSessionPairs(
  List<int> raw, {
  int mergeGapSeconds = kWatchSessionMergeGapSeconds,
}) {
  final sessions = <WatchSession>[];
  final pairCount = raw.length ~/ 2;
  for (var i = 0; i < pairCount; i++) {
    final start = raw[i * 2].clamp(0, _secondsPerDay);
    final end = raw[i * 2 + 1].clamp(0, _secondsPerDay);
    if (end <= start) {
      continue;
    }
    sessions.add(WatchSession(startSec: start, endSec: end));
  }
  if (sessions.isEmpty) {
    return const [];
  }
  sessions.sort((a, b) {
    final startCmp = a.startSec.compareTo(b.startSec);
    return startCmp != 0 ? startCmp : a.endSec.compareTo(b.endSec);
  });

  final merged = <int>[sessions.first.startSec, sessions.first.endSec];
  for (var i = 1; i < sessions.length; i++) {
    final current = sessions[i];
    final lastEnd = merged.last;
    if (current.startSec <= lastEnd + mergeGapSeconds) {
      if (current.endSec > lastEnd) {
        merged[merged.length - 1] = current.endSec;
      }
    } else {
      merged.add(current.startSec);
      merged.add(current.endSec);
    }
  }
  return merged;
}

/// 将存储的扁平偶数组解码为有序的 [WatchSession] 列表。
List<WatchSession> decodeWatchSessions(
  List<int>? pairs, {
  int mergeGapSeconds = kWatchSessionMergeGapSeconds,
}) {
  if (pairs == null || pairs.length < 2) {
    return const [];
  }
  final normalized = normalizeWatchSessionPairs(pairs, mergeGapSeconds: mergeGapSeconds);
  return [
    for (var i = 0; i < normalized.length; i += 2) WatchSession(startSec: normalized[i], endSec: normalized[i + 1]),
  ];
}

/// 深拷贝并规整 `dailyWatchSessions`。
Map<String, List<int>> cloneWatchSessionMap(Map<String, List<int>> source) {
  final result = <String, List<int>>{};
  for (final entry in source.entries) {
    final normalized = normalizeWatchSessionPairs(entry.value);
    if (normalized.isNotEmpty) {
      result[entry.key] = normalized;
    }
  }
  return result;
}

/// 区间并集（幂等）：合并 [base] 与 [delta]，不修改任何入参。
Map<String, List<int>> mergeWatchSessionMaps(
  Map<String, List<int>> base,
  Map<String, List<int>> delta, {
  int mergeGapSeconds = kWatchSessionMergeGapSeconds,
}) {
  final result = cloneWatchSessionMap(base);
  for (final entry in delta.entries) {
    if (entry.value.length < 2) {
      continue;
    }
    final combined = <int>[
      ...?result[entry.key],
      ...entry.value,
    ];
    final normalized = normalizeWatchSessionPairs(combined, mergeGapSeconds: mergeGapSeconds);
    if (normalized.isNotEmpty) {
      result[entry.key] = normalized;
    }
  }
  return result;
}

/// 返回新映射；[delta] 中的正数秒数累加到 [base]，不修改任何入参。
Map<String, int> mergeWatchDays(
  Map<String, int> base,
  Map<String, int> delta,
) {
  final result = Map<String, int>.from(base);
  for (final entry in delta.entries) {
    if (entry.value <= 0) {
      continue;
    }
    result[entry.key] = (result[entry.key] ?? 0) + entry.value;
  }
  return result;
}
