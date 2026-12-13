import 'dart:async';

import 'package:get/get.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'package:simple_live_app/app/log.dart';

/// 屏幕常亮服务：按播放路引用计数管理 `WakelockPlus`，仅在最后一路释放后关闭常亮。
///
/// * 起播（`playing=true`）时持有一份，暂停 / 停止 / 关闭房间 / 下播时释放；
/// * 断线重连与切换线路时不释放，避免短暂空窗导致熄屏；
/// * 同一持有者重复 acquire 仅刷新原因不重复计数，release 幂等。
class ScreenAwakeService extends GetxService {
  static ScreenAwakeService get instance => Get.find<ScreenAwakeService>();

  /// 常亮开关的实际执行入口；测试注入假实现，避免碰平台通道。
  final Future<void> Function(bool enable) _toggle;

  ScreenAwakeService({Future<void> Function(bool enable)? toggle}) : _toggle = toggle ?? _defaultToggle;

  static Future<void> _defaultToggle(bool enable) async {
    await WakelockPlus.toggle(enable: enable);
  }

  final Map<Object, String> _holders = {};

  bool _enabled = false;

  /// 当前持有常亮的持有者数量（调试与测试用）。
  int get holderCount => _holders.length;

  /// 应用侧视角的常亮状态（不代表系统实际状态）。
  bool get enabled => _enabled;

  /// 登记一路需要常亮。同一 owner 重复登记只刷新原因，不重复计数。
  void acquire(Object owner, {String reason = ''}) {
    final wasEmpty = _holders.isEmpty;
    _holders[owner] = reason;
    if (wasEmpty) {
      _apply(true);
    }
  }

  /// 释放一路。未登记过的 owner 静默返回（幂等）。
  void release(Object owner) {
    if (_holders.remove(owner) == null) {
      return;
    }
    if (_holders.isEmpty) {
      _apply(false);
    }
  }

  /// 全量释放（app 退出 / 定时关闭）。
  Future<void> releaseAll() async {
    _holders.clear();
    if (_enabled) {
      await _applyAwait(false);
    }
  }

  /// 不 await：调用方是播放事件回调，不该被平台通道往返拖住。
  void _apply(bool enable) {
    unawaited(_applyAwait(enable));
  }

  Future<void> _applyAwait(bool enable) async {
    _enabled = enable;
    try {
      await _toggle(enable);
    } catch (e, s) {
      Log.e('屏幕常亮切换失败（enable=$enable）: $e', s);
    }
  }
}
