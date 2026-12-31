import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';

typedef TimeShiftOptions = ({int seconds, int budgetMiB});
typedef SeekRange = ({double start, double end});
typedef CacheSample = ({double position, List<SeekRange> ranges});

/// mpv 返回的区间没有排序，也可能相互覆盖。只展示最新的连续区间，绝不跨空洞 seek。
SeekRange? timeShiftWindow(List<SeekRange> ranges, int seconds) {
  final valid = ranges.where((r) => r.start.isFinite && r.end.isFinite && r.end > r.start).toList()
    ..sort((a, b) => b.end.compareTo(a.end));
  if (valid.isEmpty) return null;
  final end = valid.first.end;
  var start = valid.first.start;
  for (final range in valid.skip(1)) {
    if (range.end < start) break;
    start = math.min(start, range.start);
  }
  start = math.max(start, end - seconds);
  return end - start >= 1 ? (start: start, end: end) : null;
}

/// 所有位置都是本次媒体时间轴上的秒数。拖动时冻结显示，松手后按最新范围复核。
class LiveTimeShiftController extends ChangeNotifier {
  LiveTimeShiftController({
    required this.read,
    required this.seek,
    required this.reopen,
    required this.play,
    required this.tip,
    required this.onDrag,
    required this.clearDanmaku,
    this.isSeekBlocked,
    this.onSeekBlocked,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final CacheSample? Function() read;
  final Future<void> Function(double) seek;
  final Future<void> Function() reopen;
  final Future<void> Function() play;
  final ValueChanged<String> tip;
  final ValueChanged<bool> onDrag;
  final VoidCallback clearDanmaku;
  final bool Function()? isSeekBlocked;
  final VoidCallback? onSeekBlocked;
  final DateTime Function() _now;

  Timer? _timer;
  int _session = 0;
  int _seconds = 0;
  double _position = 0;
  double? _preview;
  SeekRange? _window;
  DateTime? _pausedAt;
  DateTime? _lastAdvance;
  DateTime? _settlingUntil;
  double? _lastEnd;
  bool _behind = false;
  bool _busy = false;
  bool _nativeSeeking = false;
  bool _verifyLive = false;
  bool _disposed = false;

  SeekRange? get window => _window;
  bool get dragging => _preview != null;
  bool get behind => _behind;
  bool get active => _timer != null;
  bool get nativeSeeking => _nativeSeeking;
  bool get seeking => _busy || (_settlingUntil?.isAfter(_now()) ?? false);
  bool get interacting => dragging || seeking;
  double get position => _position;
  double get displayPosition => _preview ?? _position;
  bool get _stalled => _lastAdvance != null && _now().difference(_lastAdvance!) >= const Duration(seconds: 10);

  void start(int seconds) {
    if (_disposed) return;
    reset();
    _seconds = seconds;
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => sample());
  }

  void reset() {
    if (_disposed) return;
    _session++;
    _busy = false;
    if (!active) return;
    _timer?.cancel();
    _timer = null;
    _window = null;
    _pausedAt = _settlingUntil = _lastAdvance = null;
    _lastEnd = null;
    _behind = _verifyLive = false;
    cancelDrag();
    notifyListeners();
  }

  void _setBehind(bool value) {
    if (value && !_behind) clearDanmaku();
    _behind = value;
  }

  SeekRange? _refresh() {
    CacheSample? data;
    try {
      data = read();
    } catch (error) {
      // 旧内核无法读取节点时停掉采样，普通直播仍可继续。
      debugPrint('无法读取直播缓存: ${LogSanitizer.sanitizeError(error)}');
      reset();
      return null;
    }
    if (data == null || !data.position.isFinite) return null;
    _position = data.position;
    final next = timeShiftWindow(data.ranges, _seconds);
    if (next != null && next.end != _lastEnd) {
      _lastAdvance = _now();
      _lastEnd = next.end;
    }
    return next;
  }

  void sample() {
    if (!active || _busy) return;
    final next = _refresh();
    // 拖动中仍检查缓存是否在增长，避免长按后把正常播放当作停滞。
    if (!active || dragging) return;
    _window = next;
    if (next != null && _pausedAt != null) _setBehind(true);
    if (!seeking) {
      if (_verifyLive) {
        _verifyLive = false;
        if (next == null || next.end - _position > 3 || _stalled) {
          unawaited(_jump(null, reload: true));
          return;
        }
        _setBehind(false);
      } else if (next != null && _pausedAt == null && _behind && next.end - _position <= 1) {
        _setBehind(false);
      }
    }
    notifyListeners();
  }

  void playingChanged(bool playing) {
    if (!active) return;
    if (!playing) {
      _verifyLive = false;
      _pausedAt ??= _now();
      if (_window != null) _setBehind(true);
    } else if (_pausedAt != null) {
      final elapsed = _now().difference(_pausedAt!);
      _pausedAt = null;
      // 恢复时 mpv 会立即开始读包。先保留暂停期间的停滞状态，避免把积压的旧包当成最新直播。
      final stalled = _stalled;
      final next = _refresh();
      if (_behind && (elapsed.inSeconds >= _seconds || next == null || _position < next.start - 0.5 || stalled)) {
        tip('暂停位置已过期，正在回到直播');
        unawaited(_jump(null, reload: stalled));
      }
    }
    notifyListeners();
  }

  void beginDrag(double target) {
    if (dragging || _busy || _window == null) return;
    if (isSeekBlocked?.call() ?? false) {
      onSeekBlocked?.call();
      return;
    }
    onDrag(true);
    _preview = target;
    notifyListeners();
  }

  void preview(double target) {
    if (!dragging) return;
    _preview = target;
    notifyListeners();
  }

  void cancelDrag() {
    if (_disposed || !dragging) return;
    _preview = null;
    onDrag(false);
    notifyListeners();
  }

  Future<void> endDrag(double target) async {
    if (!dragging) return;
    final range = _window;
    cancelDrag();
    if (range == null || !target.isFinite) return;
    await _jump(target >= range.end - 0.5 ? null : target);
  }

  Future<void> goLive() => _jump(null);

  Future<void> _jump(double? target, {bool reload = false}) async {
    if (!active || _busy) return;
    if (isSeekBlocked?.call() ?? false) {
      cancelDrag();
      onSeekBlocked?.call();
      return;
    }
    final session = _session;
    _busy = true;
    cancelDrag();
    final live = target == null;
    try {
      final stalled = _stalled;
      final previous = _window;
      final next = _window = _refresh();
      if (session != _session) return;
      if (reload || (live && (stalled || next == null))) {
        await reopen();
        return;
      }
      if (next == null ||
          (!live &&
              (!target.isFinite ||
                  target < next.start ||
                  target > next.end ||
                  (previous != null && next.end < previous.end - 1)))) {
        tip('该位置已不在缓存中');
        return;
      }
      // 右端是最后一个完整关键帧区间的边界，略向内取点，避免触发底层网络 seek。
      final destination = live ? next.end - 0.1 : (target * 1000).ceil() / 1000;
      if (_disposed || session != _session) return;
      _nativeSeeking = true;
      try {
        await seek(destination);
      } catch (_) {
        if (!live) rethrow;
        if (!_disposed && session == _session) await reopen();
        return;
      } finally {
        _nativeSeeking = false;
      }
      if (_disposed || session != _session) return;
      _position = destination;
      _settlingUntil = _now().add(const Duration(seconds: 2));
      _verifyLive = live;
      if (!live) _setBehind(true);
      if (_pausedAt != null) {
        _pausedAt = live ? null : _now();
        if (live) {
          await play();
          if (_disposed || session != _session) return;
        }
      }
    } catch (error) {
      if (session == _session) {
        tip('跳转失败，请刷新直播');
        debugPrint('直播时移跳转失败: ${LogSanitizer.sanitizeError(error)}');
      }
    } finally {
      if (session == _session) {
        _busy = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _nativeSeeking = false;
    _preview = null;
    _session++;
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}
