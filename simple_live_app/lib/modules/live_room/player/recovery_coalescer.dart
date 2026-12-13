/// 播放恢复（重拉/换线）合并闸门。
///
/// 一次坏分片会同时产生解码噪音、tcp 错误与 EOS 事件；若不合并，每条都触发
/// 一次重拉，几秒内就能把直播缓冲反复清零。本类保证：
/// - **单飞**：同一时刻只允许一个恢复在执行；
/// - **冷却**：距上次申请不足 [cooldown] 的失败并入已处理的那一次（去抖而非
///   丢弃 —— 冷却期后仍会放行新的恢复）。
///
/// 纯状态机：无 Timer、时钟可注入，便于单测钉住去抖语义。
class RecoveryCoalescer {
  RecoveryCoalescer({
    this.cooldown = const Duration(milliseconds: 1500),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// 两次恢复之间的最小间隔。
  final Duration cooldown;

  final DateTime Function() _now;

  bool _inFlight = false;
  DateTime? _lastAcquiredAt;

  /// 申请一次恢复执行权。已有恢复在执行、或仍在冷却期内时返回 false。
  bool tryAcquire() {
    if (_inFlight) {
      return false;
    }
    final now = _now();
    final last = _lastAcquiredAt;
    if (last != null && now.difference(last) < cooldown) {
      return false;
    }
    _inFlight = true;
    _lastAcquiredAt = now;
    return true;
  }

  /// 释放执行权。冷却仍从上次申请时刻起算，防止刚释放就被下一波事件灌满。
  void release() {
    _inFlight = false;
  }

  /// 手动换房/换清晰度等外部动作后立即解除抑制。
  void reset() {
    _inFlight = false;
    _lastAcquiredAt = null;
  }
}
