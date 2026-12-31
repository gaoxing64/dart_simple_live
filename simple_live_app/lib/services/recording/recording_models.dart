/// 直播录制与独立弹幕保存的纯数据模型与枚举定义。
library;

enum DanmakuFormat {
  xml,
  ass;

  String get label => name.toUpperCase();

  // 历史录制与异常恢复按原始文件名识别，不依赖用户当前偏好。
  static DanmakuFormat fromPath(String path) =>
      path.toLowerCase().endsWith('.ass') || path.toLowerCase().endsWith('.ass.part') ? ass : xml;
}

/// 持久化使用固定值，旧版的 0 和 1 分别保留 XML 与仅视频。
enum RecordingContentMode {
  videoAndDanmaku(0, DanmakuFormat.xml),
  videoAndAss(2, DanmakuFormat.ass),
  videoOnly(1, null);

  const RecordingContentMode(this.storageValue, this.danmakuFormat);

  /// 设置项中用于表示「未记忆偏好，下次录制时询问」的哨兵值。
  static const int askEveryTimeStorageValue = -1;

  /// 供设置页 [SettingsMenu] 使用的选项表（含「下次录制时询问」）。
  static Map<int, String> get settingsMenuMap => {
        askEveryTimeStorageValue: '下次录制时询问',
        for (final mode in values) mode.storageValue: mode.label,
      };

  final int storageValue;
  final DanmakuFormat? danmakuFormat;
  String get label => danmakuFormat == null ? '仅视频' : '视频和弹幕（${danmakuFormat!.label}）';

  static RecordingContentMode? fromStorageValue(int? value) {
    for (final mode in values) {
      if (mode.storageValue == value) return mode;
    }
    return null;
  }
}

/// 录制输出容器（按首选与有限回退顺序定义）。
enum RecordingContainer {
  mkv('mkv', 'MKV'),
  flv('flv', 'FLV'),
  ts('ts', 'MPEG-TS');

  const RecordingContainer(this.extension, this.label);

  final String extension;
  final String label;

  static RecordingContainer? fromExtension(String ext) {
    final normalized = ext.toLowerCase().replaceFirst('.', '');
    for (final value in values) {
      if (value.extension == normalized) {
        return value;
      }
    }
    return null;
  }
}

/// 输入直播流协议/容器分类，用于决定备用容器候选列表。
enum RecordingStreamKind {
  flv,
  hls,
  unknown;

  /// 根据播放地址或线路标签推断输入流类型。
  static RecordingStreamKind infer({
    String? url,
    String? kindLabel,
  }) {
    final label = (kindLabel ?? '').toLowerCase();
    if (label.contains('flv')) return RecordingStreamKind.flv;
    if (label.contains('hls') || label.contains('m3u8')) return RecordingStreamKind.hls;

    final raw = (url ?? '').toLowerCase();
    final pathOnly = raw.split('?').first.split('#').first;
    if (pathOnly.endsWith('.flv')) return RecordingStreamKind.flv;
    if (pathOnly.endsWith('.m3u8') || pathOnly.contains('/hls')) {
      return RecordingStreamKind.hls;
    }
    return RecordingStreamKind.unknown;
  }

  /// 返回「首选 MKV + 有限兼容回退」容器列表。
  List<RecordingContainer> get candidateContainers => switch (this) {
        RecordingStreamKind.flv => const [
            RecordingContainer.mkv,
            RecordingContainer.flv,
          ],
        RecordingStreamKind.hls => const [
            RecordingContainer.mkv,
            RecordingContainer.ts,
          ],
        RecordingStreamKind.unknown => const [
            RecordingContainer.mkv,
            RecordingContainer.flv,
            RecordingContainer.ts,
          ],
      };
}

/// 录制会话生命周期状态。
enum RecordingState {
  idle,
  preparing,
  recording,
  finalizing,
  waitingRecovery,
  failed;

  bool get isActive =>
      this == RecordingState.preparing ||
      this == RecordingState.recording ||
      this == RecordingState.finalizing ||
      this == RecordingState.waitingRecovery;

  bool get isBusy =>
      this == RecordingState.preparing || this == RecordingState.recording || this == RecordingState.finalizing;

  String get displayLabel => switch (this) {
        RecordingState.idle => '未录制',
        RecordingState.preparing => '正在准备',
        RecordingState.recording => '录制中',
        RecordingState.finalizing => '正在保存',
        RecordingState.waitingRecovery => '等待重连',
        RecordingState.failed => '录制失败',
      };
}

/// 弹幕文件保存健康状态（与视频状态解耦：弹幕异常不终止视频录制）。
enum DanmakuRecordingHealth {
  disabled,
  healthy,
  disconnected,
  writeError;

  String get displayLabel => switch (this) {
        DanmakuRecordingHealth.disabled => '不保存弹幕',
        DanmakuRecordingHealth.healthy => '弹幕正常',
        DanmakuRecordingHealth.disconnected => '弹幕已断开',
        DanmakuRecordingHealth.writeError => '弹幕写入异常',
      };
}

/// 录制停止原因分类。
enum RecordingStopReason {
  userStopped('已停止并保存'),
  targetClosed('录制房间已关闭，已保存'),
  roomSwitched('切换房间前已停止并保存'),
  timerExit('定时关闭前已保存'),
  systemStop('系统停止播放，已保存'),
  streamEnded('直播已结束，已保存'),
  storageLow('可用空间不足，已自动保存'),
  writeError('写入失败，已停止录制'),
  backendUnsupported('当前播放内核不支持录制封装'),
  startFailed('启动录制失败'),
  appTerminated('应用异常退出');

  const RecordingStopReason(this.label);

  final String label;
}

/// 录制时间基准锚点方式（用于透明度与误差排查）。
enum RecordingAnchorSource {
  demuxerCacheEstimate,
  monotonicWriteStart,
}

/// 录制启动结果错误类别。
enum RecordingFailureKind {
  /// 当前封装器/格式不被播放内核支持（允许在候选容器内有限回退）。
  unsupportedContainer,

  /// 播放内核完全未编译任何录制封装器（继续尝试备用容器无意义）。
  backendMissingMuxer,

  /// 权限不足或目录不可写（不回退容器）。
  permissionDenied,

  /// 磁盘空间不足（不回退容器）。
  diskFull,

  /// 启动后无有效写入或超时（不假装成功）。
  noMediaData,

  /// 写入过程出错或内核中止录制。
  writeFailed,

  /// 其他 IO 或内核异常。
  ioError,
}

/// 锁定录制对象时的不可变身份快照。
class RecordingTargetIdentity {
  const RecordingTargetIdentity({
    required this.tileId,
    required this.siteId,
    required this.siteName,
    required this.roomId,
    required this.roomTitle,
    required this.anchorName,
    required this.qualityLabel,
    required this.streamKind,
    required this.taskId,
    this.isLive = true,
    this.isRecord = false,
  });

  final int tileId;
  final String siteId;
  final String siteName;
  final String roomId;
  final String roomTitle;
  final String anchorName;
  final String qualityLabel;
  final RecordingStreamKind streamKind;
  final String taskId;
  final bool isLive;
  final bool isRecord;

  RecordingTargetIdentity copyWith({
    String? roomId,
    String? roomTitle,
    String? anchorName,
    String? qualityLabel,
    RecordingStreamKind? streamKind,
    bool? isLive,
    bool? isRecord,
  }) {
    return RecordingTargetIdentity(
      tileId: tileId,
      siteId: siteId,
      siteName: siteName,
      roomId: roomId ?? this.roomId,
      roomTitle: roomTitle ?? this.roomTitle,
      anchorName: anchorName ?? this.anchorName,
      qualityLabel: qualityLabel ?? this.qualityLabel,
      streamKind: streamKind ?? this.streamKind,
      taskId: taskId,
      isLive: isLive ?? this.isLive,
      isRecord: isRecord ?? this.isRecord,
    );
  }

  String get displayAnchor => anchorName.trim().isNotEmpty ? anchorName.trim() : roomId;

  String get displayTitle => roomTitle.trim().isNotEmpty ? roomTitle.trim() : displayAnchor;
}

/// 单个录制分段的最终结果记录。
class RecordingSegmentResult {
  const RecordingSegmentResult({
    required this.taskId,
    required this.segmentIndex,
    required this.siteName,
    required this.anchorName,
    required this.roomTitle,
    required this.container,
    required this.videoPath,
    required this.startedAt,
    required this.endedAt,
    required this.duration,
    required this.videoBytes,
    required this.videoOk,
    this.videoTempPath,
    this.danmakuPath,
    this.danmakuTempPath,
    this.danmakuCount = 0,
    this.danmakuOk = false,
    this.danmakuExpected = false,
    this.anchorSource = RecordingAnchorSource.monotonicWriteStart,
    this.recovered = false,
    this.errorMessage,
  });

  final String taskId;
  final int segmentIndex;
  final String siteName;
  final String anchorName;
  final String roomTitle;
  final RecordingContainer container;
  final String videoPath;
  final String? videoTempPath;
  final String? danmakuPath;
  final String? danmakuTempPath;
  final DateTime startedAt;
  final DateTime endedAt;
  final Duration duration;
  final int videoBytes;
  final int danmakuCount;
  final bool videoOk;
  final bool danmakuOk;
  final bool danmakuExpected;
  final RecordingAnchorSource anchorSource;
  final bool recovered;
  final String? errorMessage;

  DanmakuFormat? get danmakuFormat => danmakuPath == null ? null : DanmakuFormat.fromPath(danmakuPath!);

  bool get hasPairedDanmaku => danmakuExpected && danmakuPath != null && danmakuOk;

  bool get hasIssue => !videoOk || (danmakuExpected && !danmakuOk) || (errorMessage?.isNotEmpty ?? false);
}

/// 暴露给 UI 的不可变会话状态快照。
class RecordingSessionSnapshot {
  const RecordingSessionSnapshot({
    this.state = RecordingState.idle,
    this.target,
    this.contentMode,
    this.outputDirectory,
    this.segmentIndex = 0,
    this.elapsed = Duration.zero,
    this.currentSegmentElapsed = Duration.zero,
    this.currentSegmentBytes = 0,
    this.danmakuHealth = DanmakuRecordingHealth.disabled,
    this.danmakuCount = 0,
    this.container,
    this.completedSegments = const [],
    this.lastStopReason,
    this.lastError,
    this.storageWarning,
    this.anchorSource,
  });

  final RecordingState state;
  final RecordingTargetIdentity? target;
  final RecordingContentMode? contentMode;
  final String? outputDirectory;
  final int segmentIndex;

  /// 本次任务累计有效录制时长（不包含 waitingRecovery 空档）。
  final Duration elapsed;

  /// 当前分段的独立计时。
  final Duration currentSegmentElapsed;

  final int currentSegmentBytes;
  final DanmakuRecordingHealth danmakuHealth;
  final int danmakuCount;
  final RecordingContainer? container;
  final List<RecordingSegmentResult> completedSegments;
  final RecordingStopReason? lastStopReason;
  final String? lastError;
  final String? storageWarning;
  final RecordingAnchorSource? anchorSource;

  bool get isActive => state.isActive;

  bool isRecordingTile(int tileId) => isActive && target?.tileId == tileId;

  int get totalSegmentCount => completedSegments.length + (state == RecordingState.recording ? 1 : 0);

  /// 生成用于常驻红点旁/控制条的简洁状态文字（不单靠颜色表达状态）。
  String get badgeLabel {
    final clock = formatRecordingDuration(elapsed);
    final base = switch (state) {
      RecordingState.idle => '',
      RecordingState.preparing => '正在准备',
      RecordingState.recording => '录制 $clock',
      RecordingState.finalizing => '正在保存',
      RecordingState.waitingRecovery => '等待重连 $clock',
      RecordingState.failed => '录制失败',
    };
    if (state == RecordingState.recording &&
        (danmakuHealth == DanmakuRecordingHealth.disconnected || danmakuHealth == DanmakuRecordingHealth.writeError)) {
      return '$base · ${danmakuHealth.displayLabel}';
    }
    return base;
  }
}

/// 启动录制请求的返回结果。
enum RecordingStartOutcome {
  started,
  cancelled,
  busyWithOther,
  alreadyRecording,
  notLive,
  notAtLiveEdge,
  paused,
  permissionDenied,
  storageLow,
  unsupportedBackend,
  failed,
}

class RecordingStartResult {
  const RecordingStartResult({
    required this.outcome,
    this.message,
    this.conflictTarget,
    this.container,
  });

  final RecordingStartOutcome outcome;
  final String? message;
  final RecordingTargetIdentity? conflictTarget;
  final RecordingContainer? container;

  bool get ok => outcome == RecordingStartOutcome.started;
}

/// 持久化在本地的最小任务清单项（严禁包含直链、请求头、Cookie、凭据或弹幕正文）。
class RecordingManifestSegment {
  const RecordingManifestSegment({
    required this.segmentIndex,
    required this.containerExtension,
    required this.videoTempRelativePath,
    required this.videoFinalRelativePath,
    required this.startedAtIso,
    required this.videoFinalized,
    this.danmakuTempRelativePath,
    this.danmakuFinalRelativePath,
    this.danmakuExpected = false,
    this.danmakuFinalized = false,
    this.danmakuCount = 0,
    this.videoBytes = 0,
    this.durationMs = 0,
  });

  final int segmentIndex;
  final String containerExtension;
  final String videoTempRelativePath;
  final String videoFinalRelativePath;
  final String? danmakuTempRelativePath;
  final String? danmakuFinalRelativePath;
  final bool danmakuExpected;
  final bool videoFinalized;
  final bool danmakuFinalized;
  final String startedAtIso;
  final int danmakuCount;
  final int videoBytes;
  final int durationMs;

  RecordingManifestSegment copyWith({
    bool? videoFinalized,
    bool? danmakuFinalized,
    int? danmakuCount,
    int? videoBytes,
    int? durationMs,
  }) {
    return RecordingManifestSegment(
      segmentIndex: segmentIndex,
      containerExtension: containerExtension,
      videoTempRelativePath: videoTempRelativePath,
      videoFinalRelativePath: videoFinalRelativePath,
      danmakuTempRelativePath: danmakuTempRelativePath,
      danmakuFinalRelativePath: danmakuFinalRelativePath,
      danmakuExpected: danmakuExpected,
      videoFinalized: videoFinalized ?? this.videoFinalized,
      danmakuFinalized: danmakuFinalized ?? this.danmakuFinalized,
      startedAtIso: startedAtIso,
      danmakuCount: danmakuCount ?? this.danmakuCount,
      videoBytes: videoBytes ?? this.videoBytes,
      durationMs: durationMs ?? this.durationMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'segmentIndex': segmentIndex,
        'containerExtension': containerExtension,
        'videoTempRelativePath': videoTempRelativePath,
        'videoFinalRelativePath': videoFinalRelativePath,
        if (danmakuTempRelativePath != null) 'danmakuTempRelativePath': danmakuTempRelativePath,
        if (danmakuFinalRelativePath != null) 'danmakuFinalRelativePath': danmakuFinalRelativePath,
        'danmakuExpected': danmakuExpected,
        'videoFinalized': videoFinalized,
        'danmakuFinalized': danmakuFinalized,
        'startedAtIso': startedAtIso,
        'danmakuCount': danmakuCount,
        'videoBytes': videoBytes,
        'durationMs': durationMs,
      };

  static RecordingManifestSegment? fromJson(Map<String, dynamic> json) {
    final seg = json['segmentIndex'];
    final ext = json['containerExtension'];
    final vTemp = json['videoTempRelativePath'];
    final vFinal = json['videoFinalRelativePath'];
    final startedAtIso = json['startedAtIso'];
    if (seg is! int || ext is! String || vTemp is! String || vFinal is! String || startedAtIso is! String) {
      return null;
    }
    return RecordingManifestSegment(
      segmentIndex: seg,
      containerExtension: ext,
      videoTempRelativePath: vTemp,
      videoFinalRelativePath: vFinal,
      danmakuTempRelativePath: json['danmakuTempRelativePath'] as String?,
      danmakuFinalRelativePath: json['danmakuFinalRelativePath'] as String?,
      danmakuExpected: json['danmakuExpected'] == true,
      videoFinalized: json['videoFinalized'] == true,
      danmakuFinalized: json['danmakuFinalized'] == true,
      startedAtIso: startedAtIso,
      danmakuCount: (json['danmakuCount'] as num?)?.toInt() ?? 0,
      videoBytes: (json['videoBytes'] as num?)?.toInt() ?? 0,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 单个录制任务的本地恢复清单。
class RecordingTaskManifest {
  const RecordingTaskManifest({
    required this.taskId,
    required this.baseDirectory,
    required this.siteName,
    required this.anchorName,
    required this.roomTitle,
    required this.closedCleanly,
    required this.recoveryScanned,
    required this.segments,
    this.recoveryStatus,
  });

  final String taskId;
  final String baseDirectory;
  final String siteName;
  final String anchorName;
  final String roomTitle;
  final bool closedCleanly;
  final bool recoveryScanned;
  final String? recoveryStatus;
  final List<RecordingManifestSegment> segments;

  RecordingTaskManifest copyWith({
    bool? closedCleanly,
    bool? recoveryScanned,
    String? recoveryStatus,
    List<RecordingManifestSegment>? segments,
  }) {
    return RecordingTaskManifest(
      taskId: taskId,
      baseDirectory: baseDirectory,
      siteName: siteName,
      anchorName: anchorName,
      roomTitle: roomTitle,
      closedCleanly: closedCleanly ?? this.closedCleanly,
      recoveryScanned: recoveryScanned ?? this.recoveryScanned,
      recoveryStatus: recoveryStatus ?? this.recoveryStatus,
      segments: segments ?? this.segments,
    );
  }

  Map<String, dynamic> toJson() => {
        'version': 1,
        'taskId': taskId,
        'baseDirectory': baseDirectory,
        'siteName': siteName,
        'anchorName': anchorName,
        'roomTitle': roomTitle,
        'closedCleanly': closedCleanly,
        'recoveryScanned': recoveryScanned,
        if (recoveryStatus != null) 'recoveryStatus': recoveryStatus,
        'segments': [for (final s in segments) s.toJson()],
      };

  static RecordingTaskManifest? fromJson(Map<String, dynamic> json) {
    final taskId = json['taskId'];
    final baseDir = json['baseDirectory'];
    if (taskId is! String || baseDir is! String) {
      return null;
    }
    final rawSegments = json['segments'];
    final segments = <RecordingManifestSegment>[];
    if (rawSegments is List) {
      for (final item in rawSegments) {
        if (item is Map) {
          final parsed = RecordingManifestSegment.fromJson(item.cast<String, dynamic>());
          if (parsed != null) segments.add(parsed);
        }
      }
    }
    return RecordingTaskManifest(
      taskId: taskId,
      baseDirectory: baseDir,
      siteName: (json['siteName'] as String?) ?? '',
      anchorName: (json['anchorName'] as String?) ?? '',
      roomTitle: (json['roomTitle'] as String?) ?? '',
      closedCleanly: json['closedCleanly'] == true,
      recoveryScanned: json['recoveryScanned'] == true,
      recoveryStatus: json['recoveryStatus'] as String?,
      segments: segments,
    );
  }
}

/// 格式化录制时长（`MM:SS` 或 `HH:MM:SS`）。
String formatRecordingDuration(Duration duration) {
  final totalSeconds = duration.inSeconds.clamp(0, 999 * 3600);
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    final hh = hours.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }
  return '$mm:$ss';
}

/// 格式化字节大小为人类可读字符串。
String formatRecordingBytes(int bytes) {
  if (bytes < 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
  final mb = kb / 1024;
  if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
  final gb = mb / 1024;
  return '${gb.toStringAsFixed(2)} GB';
}
