import 'dart:async';

import 'package:simple_live_app/app/log.dart';

/// 全局事件
class EventBus {
  /// 点击了底部导航
  static const String kBottomNavigationBarClicked = "BottomNavigationBarClicked";

  /// 用户按了Esc
  static const String kEscapePressed = "EscapePressed";

  /// 音量均衡开关变更，播放器需要实时增删 af 滤波链
  static const String kVolumeNormalizeChanged = "VolumeNormalizeChanged";

  /// 最大音量设置变更，播放器需要实时重设 mpv 的 volume-max
  static const String kPlayerMaxVolumeChanged = "PlayerMaxVolumeChanged";

  /// Stats 覆盖层后端变更，播放器需要在自绘浮层与 mpv 内置 OSD 之间收尾
  static const String kOSDBackendChanged = "OSDBackendChanged";

  /// 系统媒体控制开关变更：直播间要立刻挂上/摘掉媒体会话，不能等下一次播放事件
  static const String kMediaControlsChanged = "MediaControlsChanged";

  /// 应用内代理配置变更：直播间下次开流/重连或刷新时需应用最新 http-proxy
  static const String kProxyChanged = "ProxyChanged";
  static EventBus? _instance;

  static EventBus get instance {
    _instance ??= EventBus();
    return _instance!;
  }

  final Map<String, StreamController> _streams = {};

  /// 触发事件
  void emit<T>(String name, T data) {
    if (!_streams.containsKey(name)) {
      _streams.addAll({name: StreamController.broadcast()});
    }
    Log.d("Emit Event：$name\r\n$data");

    _streams[name]!.add(data);
  }

  /// 监听事件
  StreamSubscription<dynamic> listen(String name, Function(dynamic)? onData) {
    if (!_streams.containsKey(name)) {
      _streams.addAll({name: StreamController.broadcast()});
    }
    return _streams[name]!.stream.listen(onData);
  }
}
