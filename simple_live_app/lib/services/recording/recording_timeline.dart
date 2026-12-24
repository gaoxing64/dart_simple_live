/// 录制分段单调时间轴与弹幕相对时间戳对齐。
///
/// 关键不变量：
/// 1. 使用单调时钟（[Stopwatch] 或测试注入时钟）计算相对秒数，系统壁钟 NTP 校时
///    绝不会导致弹幕相对时间倒退。
/// 2. 准备阶段短暂缓存到达的弹幕消息；确认写入起点后，只保留起点及之后的消息，
///    避免将开录前的积压消息全部挤到 `0.000` 秒。
/// 3. 单独的弹幕断线重连不重置本段视频时钟。
/// 4. 累计有效录制时长不含断流等待（`waitingRecovery`）的空档。
library;

import 'package:simple_live_app/services/recording/recording_models.dart';

/// 屏蔽检查后捕获的匿名弹幕快照（不包含用户名、UID、头像或鉴权信息）。
class RecordedDanmakuSnapshot {
  const RecordedDanmakuSnapshot({
    required this.text,
    required this.colorRgb,
    required this.mode,
    required this.unixSeconds,
    required this.receivedMonotonic,
  });

  final String text;

  /// RGB 十进制颜色（0..16777215，白色 = 16777215）。
  final int colorRgb;

  /// 1 = 普通滚动，5 = 顶部。
  final int mode;

  /// Unix 秒时间戳（来源可靠时取发送时间，否则取本机接收时间）。
  final int unixSeconds;

  /// 收到该消息时的单调时刻。
  final Duration receivedMonotonic;
}

/// 已经完成时间基准换算、准备写入 XML 的一条弹幕。
class TimedDanmakuEntry {
  const TimedDanmakuEntry({
    required this.relativeSeconds,
    required this.mode,
    required this.fontSize,
    required this.colorRgb,
    required this.unixSeconds,
    required this.sequence,
    required this.text,
  });

  final double relativeSeconds;
  final int mode;
  final int fontSize;
  final int colorRgb;
  final int unixSeconds;
  final int sequence;
  final String text;
}

/// 单个分段的单调时间轴管理器。
class SegmentTimeline {
  SegmentTimeline({
    Duration Function()? monotonicNow,
    this.maxPendingBuffer = 512,
  }) : _monotonicNow = monotonicNow ?? _defaultMonotonicNow;

  static final Stopwatch _sharedWatch = Stopwatch()..start();

  static Duration _defaultMonotonicNow() => _sharedWatch.elapsed;

  final Duration Function() _monotonicNow;
  final int maxPendingBuffer;

  Duration? _anchorMonotonic;
  Duration? _frozenAtMonotonic;
  double? _anchorMediaSeconds;
  RecordingAnchorSource _anchorSource = RecordingAnchorSource.monotonicWriteStart;
  double _lastRelativeSeconds = 0.0;
  int _sequence = 0;

  final List<RecordedDanmakuSnapshot> _pendingBeforeAnchor = [];

  bool get isAnchored => _anchorMonotonic != null;
  bool get isFrozen => _frozenAtMonotonic != null;
  RecordingAnchorSource get anchorSource => _anchorSource;
  double? get anchorMediaSeconds => _anchorMediaSeconds;
  int get emittedCount => _sequence;

  Duration now() => _monotonicNow();

  /// 在 `preparing` 阶段接收消息并短暂缓存，等待有效写入确认后筛选回放。
  void bufferPending(RecordedDanmakuSnapshot snapshot) {
    if (isAnchored || isFrozen) return;
    if (_pendingBeforeAnchor.length >= maxPendingBuffer) {
      _pendingBeforeAnchor.removeAt(0);
    }
    _pendingBeforeAnchor.add(snapshot);
  }

  /// 确认本段已开始有效写入，建立时间零点并返回落在覆盖范围内的待写弹幕。
  ///
  /// 若传入了有效的 [cacheLeadSeconds]（`demuxer-cache-time - time-pos`，来自
  /// 后端读取的缓存尾部估计），将其记录用于锚点说明；接收消息与 `stream-record`
  /// 均贴近缓存尾部（实时到达），因此保留 `[anchorTime - tolerance, ∞)` 内
  /// 的准备期消息（早于起点太久的消息会被丢弃，避免挤在第 0 秒）。
  List<TimedDanmakuEntry> confirmAnchor({
    required Duration anchorTime,
    double? mediaTimeSeconds,
    RecordingAnchorSource source = RecordingAnchorSource.monotonicWriteStart,
    Duration preAnchorWindow = const Duration(milliseconds: 200),
  }) {
    if (_anchorMonotonic != null) {
      return const [];
    }
    _anchorMonotonic = anchorTime;
    _anchorMediaSeconds = mediaTimeSeconds;
    _anchorSource = source;
    _lastRelativeSeconds = 0.0;

    final cutoff = anchorTime - preAnchorWindow;
    final flushed = <TimedDanmakuEntry>[];
    for (final item in _pendingBeforeAnchor) {
      if (item.receivedMonotonic < cutoff) {
        continue;
      }
      flushed.add(_materialize(item));
    }
    _pendingBeforeAnchor.clear();
    return flushed;
  }

  /// 将已锚定阶段的实时弹幕换算为相对秒数条目。
  /// 未锚定时应改用 [bufferPending]；已冻结后返回 null。
  TimedDanmakuEntry? accept(RecordedDanmakuSnapshot snapshot) {
    if (!isAnchored || isFrozen) {
      return null;
    }
    return _materialize(snapshot);
  }

  TimedDanmakuEntry _materialize(RecordedDanmakuSnapshot snapshot) {
    final anchor = _anchorMonotonic!;
    final rawMicros = snapshot.receivedMonotonic.inMicroseconds - anchor.inMicroseconds;
    final rawSeconds = rawMicros <= 0 ? 0.0 : rawMicros / Duration.microsecondsPerSecond;
    // 保证单调非递减：即使上游接收时间戳抖动，相对时间也不会倒退。
    final clamped = rawSeconds < _lastRelativeSeconds ? _lastRelativeSeconds : rawSeconds;
    _lastRelativeSeconds = clamped;
    _sequence += 1;
    return TimedDanmakuEntry(
      relativeSeconds: clamped,
      mode: snapshot.mode,
      fontSize: 25,
      colorRgb: snapshot.colorRgb.clamp(0, 0xFFFFFF),
      unixSeconds: snapshot.unixSeconds,
      sequence: _sequence,
      text: snapshot.text,
    );
  }

  /// 冻结本段时间轴（收尾时调用，停止接纳后续弹幕并固定本段时长）。
  Duration freeze([Duration? at]) {
    final stopTime = at ?? _monotonicNow();
    _frozenAtMonotonic ??= stopTime;
    _pendingBeforeAnchor.clear();
    return currentDuration(stopTime);
  }

  /// 本段当前有效时长。未锚定时为 0；已冻结时返回冻结时刻时长。
  Duration currentDuration([Duration? at]) {
    final anchor = _anchorMonotonic;
    if (anchor == null) return Duration.zero;
    final end = _frozenAtMonotonic ?? at ?? _monotonicNow();
    final diff = end - anchor;
    return diff.isNegative ? Duration.zero : diff;
  }
}

/// 跨分段任务级有效录制时长累计器（自动跳过断流等待空档）。
class RecordingSessionClock {
  RecordingSessionClock({Duration Function()? monotonicNow})
      : _monotonicNow = monotonicNow ?? SegmentTimeline._defaultMonotonicNow;

  final Duration Function() _monotonicNow;

  Duration _completedDuration = Duration.zero;
  SegmentTimeline? _activeSegment;

  Duration get completedDuration => _completedDuration;
  SegmentTimeline? get activeSegment => _activeSegment;

  SegmentTimeline startNewSegment() {
    final seg = SegmentTimeline(monotonicNow: _monotonicNow);
    _activeSegment = seg;
    return seg;
  }

  Duration finishActiveSegment([Duration? at]) {
    final seg = _activeSegment;
    if (seg == null) return Duration.zero;
    final segDuration = seg.freeze(at);
    _completedDuration += segDuration;
    _activeSegment = null;
    return segDuration;
  }

  void discardUnanchoredActiveSegment() {
    final seg = _activeSegment;
    if (seg != null && !seg.isAnchored) {
      seg.freeze();
      _activeSegment = null;
    }
  }

  Duration get currentSegmentElapsed => _activeSegment?.currentDuration() ?? Duration.zero;

  Duration get totalElapsed => _completedDuration + currentSegmentElapsed;
}
