/// 这次播放错误是否属于「解码噪音」。
///
/// media_kit 把 mpv 每条 error 级的 `ad`/`vd` 日志都转发到
/// `player.stream.error`。B 站 HLS 的 CDN 偶发掐掉一个分片时，残片会瞬间刷出
/// 成片 `Error decoding audio./video.` —— mpv 自己会跳过坏帧继续播，真正的
/// 会话结束由 completed(EOS) 事件驱动恢复。把这类噪音当「播放失败」处理只会
/// 触发无意义的重拉风暴（每次重拉都会清空直播缓冲，表现为永远在缓冲）。
///
/// 注意：编码不支持类错误（`Failed to initialize a decoder` 等）不在此列，
/// 它们仍然要触发换线。
bool isDecodeNoisePlaybackError(String error) {
  final text = error.trim();
  return text == 'Error decoding audio.' || text == 'Error decoding video.';
}
