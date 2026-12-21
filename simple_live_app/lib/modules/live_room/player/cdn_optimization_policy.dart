import 'package:livecore/livecore.dart';

/// CDN 优选两项开关的行为矩阵（纯逻辑，便于测试 4 种组合）。
class CdnOptimizationFlags {
  const CdnOptimizationFlags({
    required this.startupOptimize,
    required this.stallAutoOptimize,
  });

  final bool startupOptimize;
  final bool stallAutoOptimize;

  /// 是否在起播时重排线路并使用历史顺序/评分/黑名单。
  bool get shouldRankOnStartup => startupOptimize;

  /// 是否在首帧后后台测速并沉淀历史顺序。
  bool get shouldProbeAfterFirstFrame => startupOptimize;

  /// 是否在播放中记录 CDN 速度评分。
  bool get shouldRecordScores => startupOptimize;

  /// 是否在首帧后异步补充同画质候选（不打断流畅播放）。
  bool get shouldSupplementAfterFirstFrame => startupOptimize;

  /// 是否在卡顿/常规重试无效时允许自动优选换线。
  bool get shouldAutoSwitchOnStall => stallAutoOptimize;

  /// 被动学习在所有开关组合下都开启（只读已有取流结果，零额外请求/测速/提示）。
  bool get shouldPassiveLearn => true;
}

/// 保留平台原始顺序构造结构化线路信息（用于关闭起播优选时的 UI 展示与手动选线）。
List<LivePlayLine> parsePlayLinesPreserveOrder(List<String> urls) {
  final lines = <LivePlayLine>[];
  for (var i = 0; i < urls.length; i++) {
    final raw = urls[i].trim();
    if (raw.isEmpty) continue;
    final host = _hostOf(raw);
    lines.add(
      LivePlayLine(
        url: raw,
        host: host,
        kind: _kindOf(raw),
        hint: LiveLineHint.primary,
        originIndex: i,
      ),
    );
  }
  return List<LivePlayLine>.unmodifiable(lines);
}

String _hostOf(String url) {
  final sep = url.indexOf('://');
  final rest = sep >= 0 ? url.substring(sep + 3) : url;
  final end = rest.indexOf(RegExp(r'[/?#]'));
  final authority = end >= 0 ? rest.substring(0, end) : rest;
  final at = authority.lastIndexOf('@');
  final hostPort = at >= 0 ? authority.substring(at + 1) : authority;
  final host = hostPort.startsWith('[')
      ? hostPort.substring(0, (hostPort.indexOf(']') + 1).clamp(1, hostPort.length))
      : hostPort.split(':').first;
  return host.toLowerCase();
}

LiveLineKind _kindOf(String url) {
  final pathEnd = url.indexOf(RegExp(r'[?#]'));
  final path = (pathEnd >= 0 ? url.substring(0, pathEnd) : url).toLowerCase();
  if (path.endsWith('.m3u8')) return LiveLineKind.hls;
  if (path.endsWith('.flv')) return LiveLineKind.flv;
  return LiveLineKind.other;
}
