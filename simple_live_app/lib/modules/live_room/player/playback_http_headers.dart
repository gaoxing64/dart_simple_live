import 'package:simple_live_app/app/constant.dart';

/// 构造交给播放器（mpv/FFmpeg）的 HTTP 请求头。
///
/// 抖音直播在部分节点/代理下会出现 HTTP 缓存导致的持续卡顿，强制附加
/// `Cache-Control: no-cache` 与 `Pragma: no-cache` 以对齐浏览器 `Ctrl+Shift+R`。
/// 其它平台原样透传 [baseHeaders]。
Map<String, String>? buildPlaybackHttpHeaders({
  required String siteId,
  Map<String, String>? baseHeaders,
}) {
  if (siteId != Constant.kDouyin) {
    return baseHeaders;
  }
  return <String, String>{
    ...?baseHeaders,
    'Cache-Control': 'no-cache',
    'Pragma': 'no-cache',
  };
}
