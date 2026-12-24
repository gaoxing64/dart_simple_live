/// 录制内核抽象与 libmpv (`stream-record`) 实现。
///
/// 关键原则（见计划第 3 节）：
/// - `media_kit` 的 `NativePlayer.setProperty()` 会丢弃 `mpv_set_property_string()` 的返回码，
///   因此这里直接调用 libmpv C API 校验返回码，并结合属性回读、错误日志分类与真实文件增长确认启动。
/// - 仅有返回码 0、空文件或纯容器头都不算启动成功。
/// - 主动停止或切换媒体前必须清空 `stream-record`，避免下一房间继续写入旧路径。
library;

import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:media_kit/media_kit.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';
import 'package:simple_live_app/services/recording/recording_models.dart';
import 'package:simple_live_app/services/recording/recording_storage.dart';

/// 播放内核的媒体状态与时间锚点快照。
class RecordingMediaAnchor {
  const RecordingMediaAnchor({
    this.timePosSeconds,
    this.demuxerCacheTimeSeconds,
    this.audioPtsSeconds,
    this.hasVideoTrack = true,
    this.hasAudioTrack = false,
    this.paused = false,
    this.pausedForCache = false,
    this.streamUrl,
  });

  final double? timePosSeconds;
  final double? demuxerCacheTimeSeconds;
  final double? audioPtsSeconds;
  final bool hasVideoTrack;
  final bool hasAudioTrack;
  final bool paused;
  final bool pausedForCache;
  final String? streamUrl;

  /// 用于单调锚点日志的参考媒体时间（优先 `demuxer-cache-time`：新包追加在缓存尾部）。
  double? get preferredMediaTime => demuxerCacheTimeSeconds ?? timePosSeconds ?? audioPtsSeconds;
}

/// 内核异步事件（错误分类、写入中断等）。
class RecordingBackendEvent {
  const RecordingBackendEvent({
    required this.kind,
    required this.message,
  });

  final RecordingFailureKind kind;
  final String message;
}

/// 单段启动确认结果。
class RecordingBackendStartResult {
  const RecordingBackendStartResult.success({
    required this.observedBytes,
    this.anchor,
    this.anchorSource = RecordingAnchorSource.monotonicWriteStart,
  })  : ok = true,
        failureKind = null,
        message = null;

  const RecordingBackendStartResult.failure({
    required this.failureKind,
    required this.message,
  })  : ok = false,
        observedBytes = 0,
        anchor = null,
        anchorSource = RecordingAnchorSource.monotonicWriteStart;

  final bool ok;
  final int observedBytes;
  final RecordingMediaAnchor? anchor;
  final RecordingAnchorSource anchorSource;
  final RecordingFailureKind? failureKind;
  final String? message;
}

/// 录制后端抽象接口（便于在测试中替换为模拟后端）。
abstract interface class RecordingBackend {
  Stream<RecordingBackendEvent> get events;

  /// 读取当前播放器媒体状态与时间参考。
  Future<RecordingMediaAnchor?> readMediaAnchor();

  /// 启动向 [outputPath] 写入原始音视频（按 [container] 封装），并等待确认有效写入。
  Future<RecordingBackendStartResult> startSegment({
    required String outputPath,
    required RecordingContainer container,
    Duration confirmTimeout = const Duration(seconds: 6),
  });

  /// 探测目标文件当前字节数。
  Future<int> probeFileSize(String path);

  /// 停止当前写入并确认内核 `stream-record` 目标已清空。
  Future<void> stopSegment();

  /// 强制清空内核录制目标，防止切房/重开后延写旧路径。
  Future<void> clearTarget();

  void dispose();
}

/// 把 mpv 日志行分类为录制故障类别（忽略与录制无关的普通噪音）。
///
/// 日志正文仅用于匹配错误语义，不会把原始路径、URL 或鉴权信息原样写入外部日志。
RecordingBackendEvent? classifyMpvRecordingLog(String prefix, String level, String text) {
  final p = prefix.toLowerCase();
  final lvl = level.toLowerCase();
  final lower = text.toLowerCase();

  final isRecordContext = p == 'recorder' ||
      lower.contains('stream-record') ||
      lower.contains('disabling recording') ||
      lower.contains('output format not found') ||
      lower.contains('could not open output') ||
      lower.contains('error writing') ||
      lower.contains('muxer');

  if (!isRecordContext) {
    return null;
  }
  if (lvl != 'error' && lvl != 'fatal' && lvl != 'warn' && !lower.contains('disabling recording')) {
    return null;
  }

  if (lower.contains('output format not found') ||
      lower.contains('unable to find a suitable output format') ||
      lower.contains('format not recognized')) {
    return const RecordingBackendEvent(
      kind: RecordingFailureKind.unsupportedContainer,
      message: '当前播放内核未包含所选容器的录制封装器',
    );
  }
  if (lower.contains('no space left') || lower.contains('disk full') || lower.contains('not enough space')) {
    return const RecordingBackendEvent(
      kind: RecordingFailureKind.diskFull,
      message: '磁盘空间不足，无法继续写入录像',
    );
  }
  if (lower.contains('permission denied') ||
      lower.contains('read-only file system') ||
      lower.contains('access is denied')) {
    return const RecordingBackendEvent(
      kind: RecordingFailureKind.permissionDenied,
      message: '没有写入权限，请更换保存目录',
    );
  }
  if (lower.contains('disabling recording') ||
      lower.contains('error writing') ||
      lower.contains('failed to open') ||
      lower.contains('could not open') ||
      lower.contains('i/o error')) {
    return RecordingBackendEvent(
      kind: RecordingFailureKind.writeFailed,
      message: '录像写入失败：${LogSanitizer.redactText(text.trim())}',
    );
  }
  if (lvl == 'error' || lvl == 'fatal') {
    return RecordingBackendEvent(
      kind: RecordingFailureKind.ioError,
      message: '录制内核错误：${LogSanitizer.redactText(text.trim())}',
    );
  }
  return null;
}

/// 基于 `media_kit` / libmpv `stream-record` 的默认录制后端。
class MpvRecordingBackend implements RecordingBackend {
  MpvRecordingBackend(this.player) {
    _logSub = player.stream.log.listen(_onLog);
  }

  final Player player;
  final StreamController<RecordingBackendEvent> _events = StreamController<RecordingBackendEvent>.broadcast();
  StreamSubscription<PlayerLog>? _logSub;

  RecordingBackendEvent? _lastStartError;
  bool _capturingStart = false;
  bool _disposed = false;
  String _activePath = '';

  @override
  Stream<RecordingBackendEvent> get events => _events.stream;

  NativePlayer? get _native {
    final platform = player.platform;
    if (platform is NativePlayer && !platform.disposed && platform.ctx != nullptr) {
      return platform;
    }
    return null;
  }

  void _onLog(PlayerLog log) {
    if (_disposed) return;
    final event = classifyMpvRecordingLog(log.prefix, log.level, log.text);
    if (event == null) return;
    if (_capturingStart) {
      _lastStartError ??= event;
    }
    if (!_events.isClosed) {
      _events.add(event);
    }
  }

  /// 调用 `mpv_set_property_string` 并返回原生错误码（0 表示成功）。
  int _setPropertyChecked(NativePlayer native, String name, String value) {
    return using((arena) {
      final n = name.toNativeUtf8(allocator: arena);
      final v = value.toNativeUtf8(allocator: arena);
      return native.mpv.mpv_set_property_string(native.ctx, n.cast(), v.cast());
    });
  }

  Future<String> _getPropertySafe(NativePlayer native, String name) async {
    try {
      return await native.getProperty(name);
    } catch (_) {
      return '';
    }
  }

  @override
  Future<RecordingMediaAnchor?> readMediaAnchor() async {
    final native = _native;
    if (native == null) return null;
    final timePos = double.tryParse(await _getPropertySafe(native, 'time-pos'));
    final cacheTime = double.tryParse(await _getPropertySafe(native, 'demuxer-cache-time'));
    final audioPts = double.tryParse(await _getPropertySafe(native, 'audio-pts'));
    final vid = (await _getPropertySafe(native, 'vid')).trim().toLowerCase();
    final aid = (await _getPropertySafe(native, 'aid')).trim().toLowerCase();
    final pause = (await _getPropertySafe(native, 'pause')).trim().toLowerCase();
    final pausedForCache = (await _getPropertySafe(native, 'paused-for-cache')).trim().toLowerCase();
    final path = (await _getPropertySafe(native, 'path')).trim();
    return RecordingMediaAnchor(
      timePosSeconds: (timePos != null && timePos.isFinite) ? timePos : null,
      demuxerCacheTimeSeconds: (cacheTime != null && cacheTime.isFinite) ? cacheTime : null,
      audioPtsSeconds: (audioPts != null && audioPts.isFinite) ? audioPts : null,
      hasVideoTrack: vid.isNotEmpty && vid != 'no',
      hasAudioTrack: aid.isNotEmpty && aid != 'no',
      paused: pause == 'yes' || pause == 'true',
      pausedForCache: pausedForCache == 'yes' || pausedForCache == 'true',
      streamUrl: path.isEmpty ? null : path,
    );
  }

  @override
  Future<RecordingBackendStartResult> startSegment({
    required String outputPath,
    required RecordingContainer container,
    Duration confirmTimeout = const Duration(seconds: 6),
  }) async {
    final native = _native;
    if (native == null) {
      return const RecordingBackendStartResult.failure(
        failureKind: RecordingFailureKind.ioError,
        message: '播放器实例不可用或已释放',
      );
    }

    // 启动前先清空任何残留目标。
    await clearTarget();
    _lastStartError = null;
    _capturingStart = true;

    try {
      final anchor = await readMediaAnchor();
      final rc = _setPropertyChecked(native, 'stream-record', outputPath);
      if (rc < 0) {
        return RecordingBackendStartResult.failure(
          failureKind: RecordingFailureKind.ioError,
          message: '无法设置录制目标（mpv 错误码 $rc）',
        );
      }
      _activePath = outputPath;

      final readback = await _getPropertySafe(native, 'stream-record');
      if (readback.trim().isEmpty) {
        final err = _lastStartError;
        return RecordingBackendStartResult.failure(
          failureKind: err?.kind ?? RecordingFailureKind.ioError,
          message: err?.message ?? '内核未接受录制输出路径',
        );
      }

      // 轮询等待内核真正产出非空且超过最小阈值的媒体文件，
      // 期间若收到明确的容器/权限/磁盘错误立即中止，不白等超时。
      final deadline = DateTime.now().add(confirmTimeout);
      var lastBytes = 0;
      var growthTicks = 0;
      while (DateTime.now().isBefore(deadline) && !_disposed) {
        final err = _lastStartError;
        if (err != null) {
          await clearTarget();
          return RecordingBackendStartResult.failure(
            failureKind: err.kind,
            message: err.message,
          );
        }

        final currentBytes = await probeFileSize(outputPath);
        if (currentBytes > lastBytes) {
          growthTicks++;
          lastBytes = currentBytes;
        }
        if (currentBytes >= kRecordingMinValidVideoBytes && growthTicks >= 1) {
          final file = File(outputPath);
          if (await file.exists()) {
            final raf = await file.open();
            try {
              final header = await raf.read(currentBytes < 512 ? currentBytes : 512);
              if (!RecordingStorage.matchesContainerMagic(header, container)) {
                await clearTarget();
                return RecordingBackendStartResult.failure(
                  failureKind: RecordingFailureKind.unsupportedContainer,
                  message: '生成的文件头不符合 ${container.label} 格式',
                );
              }
            } finally {
              await raf.close();
            }
          }
          final postAnchor = await readMediaAnchor() ?? anchor;
          final source = postAnchor?.demuxerCacheTimeSeconds != null
              ? RecordingAnchorSource.demuxerCacheEstimate
              : RecordingAnchorSource.monotonicWriteStart;
          return RecordingBackendStartResult.success(
            observedBytes: currentBytes,
            anchor: postAnchor,
            anchorSource: source,
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }

      final err = _lastStartError;
      await clearTarget();
      if (err != null) {
        return RecordingBackendStartResult.failure(
          failureKind: err.kind,
          message: err.message,
        );
      }
      return RecordingBackendStartResult.failure(
        failureKind: RecordingFailureKind.noMediaData,
        message: lastBytes == 0 ? '未收到可写入的音视频数据（请确认当前内核包含录制封装器）' : '录制文件数据过少（$lastBytes 字节），未能确认启动',
      );
    } finally {
      _capturingStart = false;
    }
  }

  @override
  Future<int> probeFileSize(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return 0;
      return await file.length();
    } catch (_) {
      return 0;
    }
  }

  @override
  Future<void> stopSegment() async {
    await clearTarget();
    // 给予 libmpv 一个短暂窗口刷新并关闭输出句柄，避免立即校验/改名时读到未封尾文件。
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }

  @override
  Future<void> clearTarget() async {
    _activePath = '';
    final native = _native;
    if (native == null) return;
    _setPropertyChecked(native, 'stream-record', '');
    await _getPropertySafe(native, 'stream-record');
  }

  /// 当前后端记录的活动输出路径（供调试/断言）。
  String get activePath => _activePath;

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(clearTarget());
    _logSub?.cancel();
    _logSub = null;
    _events.close();
  }
}
