import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:media_kit/generated/libmpv/bindings.dart' as mpv;
import 'package:media_kit/media_kit.dart';

import 'live_time_shift.dart';

mpv.mpv_node? _field(mpv.mpv_node? node, String key) {
  if (node == null || node.format != mpv.mpv_format.MPV_FORMAT_NODE_MAP || node.u.list == nullptr) return null;
  final map = node.u.list.ref;
  if (map.keys == nullptr) return null;
  for (var i = 0; i < map.num; i++) {
    final keyPtr = map.keys[i];
    if (keyPtr == nullptr) continue;
    if (keyPtr.cast<Utf8>().toDartString() == key) return map.values[i];
  }
  return null;
}

double? _seconds(mpv.mpv_node? value) {
  if (value == null || value.format != mpv.mpv_format.MPV_FORMAT_DOUBLE) return null;
  return value.u.double_;
}

/// getProperty 只返回字符串。这里同步读取节点，并在释放前拷贝所有时间戳，
/// 不保留原生指针，也不跨 await 使用可能已被 dispose 的 ctx。
CacheSample? readTimeShiftCache(NativePlayer player) {
  if (player.disposed || player.ctx == nullptr || player.state.completed) return null;
  return using((arena) {
    final node = arena<mpv.mpv_node>();
    final result = player.mpv.mpv_get_property(
      player.ctx,
      'demuxer-cache-state'.toNativeUtf8(allocator: arena).cast(),
      mpv.mpv_format.MPV_FORMAT_NODE,
      node.cast(),
    );
    if (result < 0) return null;
    try {
      final array = _field(node.ref, 'seekable-ranges');
      if (array == null || array.format != mpv.mpv_format.MPV_FORMAT_NODE_ARRAY || array.u.list == nullptr) {
        return null;
      }
      final list = array.u.list.ref;
      final ranges = <SeekRange>[];
      for (var i = 0; i < list.num; i++) {
        final entry = list.values[i];
        final start = _seconds(_field(entry, 'start'));
        final end = _seconds(_field(entry, 'end'));
        if (start != null && end != null) ranges.add((start: start, end: end));
      }
      return (position: player.state.position.inMicroseconds / Duration.microsecondsPerSecond, ranges: ranges);
    } finally {
      player.mpv.mpv_free_node_contents(node);
    }
  });
}
