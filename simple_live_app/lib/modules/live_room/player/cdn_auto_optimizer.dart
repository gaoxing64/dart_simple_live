import 'package:flutter/foundation.dart';
import 'package:simple_live_app/modules/live_room/player/playback_starvation_detector.dart';

/// 卡顿时自动优选的结果分类。
///
/// 只有 [switched] 会触发提示「已自动切换至更优 CDN」，其余全部静默。
/// 只有 [switched]、[noCandidate]、[requestFailed] 计入冷却与频次限制；
/// 被取消的轮次不计入。
enum CdnAutoSwitchOutcome {
  switched,
  noCandidate,
  requestFailed,
  cancelledByRecovery,
  cancelledByUser,
  cancelledByExit;

  bool get countsTowardLimit => switch (this) {
        CdnAutoSwitchOutcome.switched || CdnAutoSwitchOutcome.noCandidate || CdnAutoSwitchOutcome.requestFailed => true,
        CdnAutoSwitchOutcome.cancelledByRecovery ||
        CdnAutoSwitchOutcome.cancelledByUser ||
        CdnAutoSwitchOutcome.cancelledByExit =>
          false,
      };

  bool get shouldShowToast => this == CdnAutoSwitchOutcome.switched;
}

/// 切换成功提示文案（唯一允许的优选提示）。
const String kCdnAutoSwitchSuccessToast = '已自动切换至更优 CDN';

/// 保守模式的连续缓冲触发器。
///
/// 仅当实际处于 `paused-for-cache == true`（且用户未主动暂停、未拖动时移）
/// 连续满 [stallThreshold]（默认 10 秒）时才触发。
/// 短卡顿不累加，低缓存水位或低输入速率本身不触发。
class CdnStallTracker {
  CdnStallTracker({
    this.stallThreshold = const Duration(seconds: 10),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Duration stallThreshold;
  final DateTime Function() _clock;
  DateTime? _bufferingSince;

  bool get isBuffering => _bufferingSince != null;

  void reset() {
    _bufferingSince = null;
  }

  /// 当前已连续缓冲的时长；未在缓冲中返回 [Duration.zero]。
  Duration currentStallDuration([DateTime? now]) {
    final since = _bufferingSince;
    if (since == null) return Duration.zero;
    final elapsed = (now ?? _clock()).difference(since);
    return elapsed.isNegative ? Duration.zero : elapsed;
  }

  /// 喂入一次采样；返回 true 表示实际连续缓冲已满 [stallThreshold]。
  bool add(
    PlaybackHealthSample sample, {
    bool interacting = false,
    DateTime? now,
  }) {
    final at = now ?? _clock();
    if (sample.paused || interacting || !sample.pausedForCache) {
      _bufferingSince = null;
      return false;
    }
    final since = _bufferingSince ??= at;
    return at.difference(since) >= stallThreshold;
  }
}

/// 自动优选频次与冷却限制器。
///
/// 规则：
/// - 每轮**结束后**冷却 [cooldown]（默认 60 秒）；
/// - 最近 [window]（默认 10 分钟）内最多计入 [maxAttempts]（默认 3）轮；
/// - 找不到候选或请求失败也计入；
/// - 原流恢复、用户手动切换或退出房间导致的取消不计入；
/// - 窗口到期本身不触发优选，仅解除阻止。
class CdnAutoAttemptLimiter {
  CdnAutoAttemptLimiter({
    this.cooldown = const Duration(seconds: 60),
    this.window = const Duration(minutes: 10),
    this.maxAttempts = 3,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// 进程内共享实例，避免通过退出再进入直播间绕过 60s / 10min 限频。
  static final CdnAutoAttemptLimiter shared = CdnAutoAttemptLimiter();

  final Duration cooldown;
  final Duration window;
  final int maxAttempts;
  final DateTime Function() _clock;

  final List<DateTime> _countedFinishedAt = <DateTime>[];
  DateTime? _lastCountedFinishedAt;

  void _prune(DateTime now) {
    _countedFinishedAt.removeWhere((at) => now.difference(at) >= window);
  }

  int attemptsInWindow([DateTime? now]) {
    final at = now ?? _clock();
    _prune(at);
    return _countedFinishedAt.length;
  }

  bool canAttempt([DateTime? now]) {
    final at = now ?? _clock();
    _prune(at);
    final last = _lastCountedFinishedAt;
    if (last != null && at.difference(last) < cooldown) {
      return false;
    }
    return _countedFinishedAt.length < maxAttempts;
  }

  /// 一轮自动优选结束时调用；冷却从此刻开始计时。
  void recordFinished(CdnAutoSwitchOutcome outcome, [DateTime? now]) {
    if (!outcome.countsTowardLimit) {
      return;
    }
    final at = now ?? _clock();
    _prune(at);
    _countedFinishedAt.add(at);
    _lastCountedFinishedAt = at;
  }

  @visibleForTesting
  void reset() {
    _countedFinishedAt.clear();
    _lastCountedFinishedAt = null;
  }
}

/// 从一组候选线路中为故障/卡顿切换挑选替代 CDN（与起播排序完全解耦）。
///
/// 策略：
/// - 优先从当前房间返回的候选中选择与 [blockedFamily] 不同且未被拉黑的线路；
/// - 若存在属于平台池 [poolFamilies] 的候选，优先命中（同组内保持原顺序）；
/// - 未找到任何可用替代节点组时返回 -1，避免无效换线。
int selectStallFallbackCandidate({
  required List<String> hosts,
  required String blockedFamily,
  required String Function(String host) familyOf,
  required bool Function(String host) isBlocked,
  Set<String> poolFamilies = const {},
}) {
  var fallbackIndex = -1;
  for (var i = 0; i < hosts.length; i++) {
    final host = hosts[i];
    if (host.isEmpty) continue;
    final family = familyOf(host);
    if (family.isEmpty || family == blockedFamily || isBlocked(host)) {
      continue;
    }
    if (poolFamilies.isEmpty || poolFamilies.contains(family)) {
      return i;
    }
    if (fallbackIndex < 0) {
      fallbackIndex = i;
    }
  }
  return fallbackIndex;
}
