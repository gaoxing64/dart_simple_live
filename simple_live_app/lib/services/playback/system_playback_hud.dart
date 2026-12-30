import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';

/// 宿主系统是否已经在应用上方绘制一套媒体传输控件。
///
/// Android Automotive/车机模式通常由系统 HUD 提供播放、暂停和进度控制；
/// iOS 连接独立外接显示时也可能出现同类系统控制面。此时应用自绘 OSD
/// 仍保留直播专属操作，但不再重复播放/暂停，并避开宿主控制带。
class SystemPlaybackHud {
  SystemPlaybackHud._();

  static const MethodChannel _channel = MethodChannel('com.golive.app/playback_ui');
  static final ValueNotifier<bool> active = ValueNotifier<bool>(false);

  static bool get ownsTransportControls => active.value;

  /// 系统 HUD 已经占用的动作。应用 OSD 与编辑器都从这里取得同一份名单。
  static Set<PlayerActionId> get hostOwnedActions => active.value ? const {PlayerActionId.playPause} : const {};

  static int _refreshToken = 0;

  /// 由 `main()` 在首帧前调用；App resume 时再刷新一次，覆盖外接屏热插拔。
  static Future<void> refresh() async {
    final token = ++_refreshToken;
    if (!Platform.isAndroid && !Platform.isIOS) {
      _setActive(false);
      return;
    }
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>('getPlaybackHost');
      if (token != _refreshToken) return;
      _setActive(result?['hostTransportHud'] == true);
    } on MissingPluginException {
      if (token != _refreshToken) return;
      _setActive(false);
    } catch (error) {
      if (token != _refreshToken) return;
      Log.logPrint(error);
      _setActive(false);
    }
  }

  static void _setActive(bool value) {
    if (active.value != value) {
      Log.d('系统播放 HUD 协同模式：${value ? '开启' : '关闭'}');
      active.value = value;
    }
  }

  /// 上下控制带按屏幕高度缩放，并限制在屏幕中心仍可容纳 OSD 的范围内。
  static double topGuard(double height, {bool? enabled}) =>
      (enabled ?? active.value) ? (height * 0.09).clamp(0, 72).toDouble() : 0;

  static double bottomGuard(double height, {bool? enabled}) =>
      (enabled ?? active.value) ? (height * 0.12).clamp(0, 104).toDouble() : 0;
}
