/// 全局唯一直播录制会话协调服务。
///
/// 核心不变量：
/// 1. 全局同时只录一个房间，开始时锁定 `tileId`、`siteId`、`roomId` 与 `taskId`。
/// 2. 串行锁保护 start / switch / stop / resume，杜绝重入竞态与重复收尾。
/// 3. 严格区分 `userWantsRecording` 与 `isWritingFile`：
///    停止时先撤销 `userWantsRecording` 并递增 `taskGeneration`，再异步收尾，
///    确保迟到的重连/恢复回调绝不能复活已停止任务或延写到下一房间。
/// 4. 弹幕连接与文件异常仅降级 `danmakuHealth`，不中断正在写入的视频。
/// 5. 仅视频模式完全跳过弹幕文件创建与弹幕队列。
library;

import 'dart:async';
import 'dart:io';

import 'package:get/get.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/services/recording/danmaku_ass_writer.dart';
import 'package:simple_live_app/services/recording/danmaku_writer.dart';
import 'package:simple_live_app/services/recording/danmaku_xml_writer.dart';
import 'package:simple_live_app/services/recording/recording_backend.dart';
import 'package:simple_live_app/services/recording/recording_models.dart';
import 'package:simple_live_app/services/recording/recording_recovery.dart';
import 'package:simple_live_app/services/recording/recording_storage.dart';
import 'package:simple_live_app/services/recording/recording_timeline.dart';
import 'package:synchronized/synchronized.dart';
import 'package:uuid/uuid.dart';

/// 发起录制时由房间宿主提供的实时状态与后端创建器。
class RecordingStartRequest {
  const RecordingStartRequest({
    required this.tileId,
    required this.siteId,
    required this.siteName,
    required this.roomId,
    required this.roomTitle,
    required this.anchorName,
    required this.qualityLabel,
    required this.streamKind,
    required this.isLive,
    required this.isRecord,
    required this.isPaused,
    required this.isBehindLive,
    required this.isSeekingOrDragging,
    required this.contentMode,
    required this.createBackend,
    this.customOutputDirectory,
  });

  final int tileId;
  final String siteId;
  final String siteName;
  final String roomId;
  final String roomTitle;
  final String anchorName;
  final String qualityLabel;
  final RecordingStreamKind streamKind;
  final bool isLive;
  final bool isRecord;
  final bool isPaused;
  final bool isBehindLive;
  final bool isSeekingOrDragging;
  final RecordingContentMode contentMode;
  final String? customOutputDirectory;
  final RecordingBackend Function() createBackend;
}

class _ActiveSegment {
  _ActiveSegment({
    required this.index,
    required this.paths,
    required this.timeline,
    required this.startedWallClock,
    this.danmakuWriter,
    this.danmakuExpected = false,
  });

  final int index;
  final ReservedSegmentPaths paths;
  final SegmentTimeline timeline;
  final DateTime startedWallClock;
  final DanmakuWriter? danmakuWriter;
  final bool danmakuExpected;
  int lastObservedBytes = 0;
  int stalledTicks = 0;
  bool finalized = false;
}

class _ActiveSession {
  _ActiveSession({
    required this.taskId,
    required this.generation,
    required this.target,
    required this.contentMode,
    required this.baseDirectory,
    required this.taskStem,
    required this.backend,
    required this.backendFactory,
    required this.clock,
  });

  final String taskId;
  final int generation;
  RecordingTargetIdentity target;
  final RecordingContentMode contentMode;
  final String baseDirectory;
  final String taskStem;
  final RecordingBackend backend;
  final RecordingBackend Function() backendFactory;
  final RecordingSessionClock clock;

  bool userWantsRecording = true;
  bool danmakuConnected = true;
  bool danmakuWriteFailed = false;
  int nextSegmentIndex = 1;
  int totalDanmakuCount = 0;
  _ActiveSegment? currentSegment;
  final List<RecordingSegmentResult> completedSegments = [];
  final List<RecordingManifestSegment> manifestSegments = [];
  String? storageWarning;
  StreamSubscription<RecordingBackendEvent>? eventSub;
}

class RecordingService extends GetxService {
  static RecordingService get instance => Get.find<RecordingService>();

  RecordingService({
    RecordingStorage? storage,
    RecordingRecovery? recovery,
    DateTime Function()? wallClock,
    Duration Function()? monotonicNow,
    this.monitorInterval = const Duration(seconds: 1),
    this.startConfirmTimeout = const Duration(seconds: 6),
    this.spaceWarnBytes = kRecordingSpaceWarnBytes,
    this.spaceStopBytes = kRecordingSpaceStopBytes,
    this.onTaskCompleted,
    this.onSpaceWarning,
  })  : _storage = storage ?? RecordingStorage(),
        _recovery = recovery ?? RecordingRecovery(storage: storage),
        _wallClock = wallClock ?? DateTime.now,
        _monotonicNow = monotonicNow ?? _defaultMonotonicNow;

  static final Stopwatch _sharedWatch = Stopwatch()..start();
  static Duration _defaultMonotonicNow() => _sharedWatch.elapsed;

  final RecordingStorage _storage;
  final RecordingRecovery _recovery;
  final DateTime Function() _wallClock;
  final Duration Function() _monotonicNow;
  final Duration monitorInterval;
  final Duration startConfirmTimeout;
  final int spaceWarnBytes;
  final int spaceStopBytes;

  /// 任务结束（停止 / 终态 / 错误）时的可选 UI 通知回调。
  void Function(RecordingSessionSnapshot snapshot)? onTaskCompleted;

  /// 空间不足提醒回调。
  void Function(String message)? onSpaceWarning;

  final Lock _lock = Lock();
  final Rx<RecordingSessionSnapshot> snapshot = const RecordingSessionSnapshot().obs;

  /// 已保存或启动恢复的录像列表（供 App 内「查看文件」入口展示）。
  final RxList<RecordingSegmentResult> savedSegments = <RecordingSegmentResult>[].obs;

  /// 上次启动恢复报告。
  final RxList<RecordingRecoveryReport> recoveryReports = <RecordingRecoveryReport>[].obs;

  _ActiveSession? _session;
  int _generationSeq = 0;
  Timer? _monitorTimer;
  bool _recoveryDone = false;

  RecordingState get state => snapshot.value.state;
  bool get isActive => snapshot.value.isActive;
  bool get isRecording => state == RecordingState.recording;
  RecordingTargetIdentity? get activeTarget => _session?.target;
  RecordingStorage get storage => _storage;

  bool isRecordingTile(int tileId) {
    final s = _session;
    return s != null && s.userWantsRecording && s.target.tileId == tileId;
  }

  /// 是否限制该路的暂停与时移（准备中、录制中、保存中、等待重连均受限）。
  bool blocksPauseOrSeekForTile(int tileId) {
    final s = _session;
    return s != null && s.userWantsRecording && s.target.tileId == tileId && snapshot.value.isActive;
  }

  /// 判断一组即将被移除/关闭的格子是否包含当前正在录制的房间。
  bool affectsAnyTile(Iterable<int> tileIds) {
    final s = _session;
    if (s == null || !s.userWantsRecording) return false;
    final targetTile = s.target.tileId;
    return tileIds.contains(targetTile);
  }

  /// 启动时执行一次幂等恢复扫描，将已恢复/部分可用的分段加入 [savedSegments]。
  Future<List<RecordingRecoveryReport>> runStartupRecovery() async {
    if (_recoveryDone) return recoveryReports.toList(growable: false);
    _recoveryDone = true;
    try {
      final reports = await _recovery.scanIncompleteTasks();
      recoveryReports.assignAll(reports);
      for (final report in reports) {
        savedSegments.insertAll(0, report.recoveredSegments);
      }
      return reports;
    } catch (e) {
      Log.w('录制恢复扫描失败: $e');
      return const [];
    }
  }

  /// 发起新录制任务（单槽位互斥；已有任务时返回 `busyWithOther`）。
  Future<RecordingStartResult> startRecording(RecordingStartRequest request) {
    return _lock.synchronized(() async {
      final existing = _session;
      if (existing != null && existing.userWantsRecording) {
        if (existing.target.tileId == request.tileId) {
          return RecordingStartResult(
            outcome: RecordingStartOutcome.alreadyRecording,
            message: '当前房间正在录制',
            conflictTarget: existing.target,
          );
        }
        return RecordingStartResult(
          outcome: RecordingStartOutcome.busyWithOther,
          message: '正在录制「${existing.target.displayAnchor}」，请先停止后再录制其他房间',
          conflictTarget: existing.target,
        );
      }

      // 起点检查：仅允许真实开播且处于直播点、未暂停的流起录。
      if (!request.isLive || request.isRecord) {
        return const RecordingStartResult(
          outcome: RecordingStartOutcome.notLive,
          message: '仅支持在真实开播的直播间开始录制（轮播录像暂不支持）',
        );
      }
      if (request.isPaused) {
        return const RecordingStartResult(
          outcome: RecordingStartOutcome.paused,
          message: '当前处于暂停状态，请先恢复实时播放后再开始录制',
        );
      }
      if (request.isBehindLive || request.isSeekingOrDragging) {
        return const RecordingStartResult(
          outcome: RecordingStartOutcome.notAtLiveEdge,
          message: '当前正在回看或拖动进度，请先回到直播点后再开始录制',
        );
      }

      // 目录可写与空间预检。
      final baseDir = await _storage.resolveBaseDirectory(request.customOutputDirectory);
      final writable = await _storage.ensureDirectoryWritable(baseDir);
      if (!writable.ok) {
        return RecordingStartResult(
          outcome: RecordingStartOutcome.permissionDenied,
          message: writable.error ?? '保存目录不可写',
        );
      }
      final freeBytes = await _storage.getFreeSpaceBytes(baseDir);
      if (freeBytes != null && freeBytes <= spaceStopBytes) {
        return RecordingStartResult(
          outcome: RecordingStartOutcome.storageLow,
          message: '磁盘可用空间不足（${formatRecordingBytes(freeBytes)}），无法开始录制',
        );
      }
      final initialWarning =
          (freeBytes != null && freeBytes <= spaceWarnBytes) ? '可用空间较低（${formatRecordingBytes(freeBytes)}）' : null;
      if (initialWarning != null) {
        onSpaceWarning?.call(initialWarning);
      }

      final taskId = const Uuid().v4().replaceAll('-', '');
      final generation = ++_generationSeq;
      final startedAt = _wallClock();
      final taskStem = await _storage.reserveTaskStem(
        baseDirectory: baseDir,
        siteName: request.siteName,
        anchorName: request.anchorName,
        roomTitle: request.roomTitle,
        roomId: request.roomId,
        startedAt: startedAt,
      );

      final target = RecordingTargetIdentity(
        tileId: request.tileId,
        siteId: request.siteId,
        siteName: request.siteName,
        roomId: request.roomId,
        roomTitle: request.roomTitle,
        anchorName: request.anchorName,
        qualityLabel: request.qualityLabel,
        streamKind: request.streamKind,
        taskId: taskId,
        isLive: request.isLive,
        isRecord: request.isRecord,
      );

      final backend = request.createBackend();
      final session = _ActiveSession(
        taskId: taskId,
        generation: generation,
        target: target,
        contentMode: request.contentMode,
        baseDirectory: baseDir,
        taskStem: taskStem,
        backend: backend,
        backendFactory: request.createBackend,
        clock: RecordingSessionClock(monotonicNow: _monotonicNow),
      )..storageWarning = initialWarning;

      _session = session;
      session.eventSub = backend.events.listen((event) {
        unawaited(_handleBackendEvent(session, event));
      });

      _emit(session, RecordingState.preparing);

      final startRes = await _startNextSegmentLocked(session);
      if (startRes.ok) {
        _startMonitor();
        return startRes;
      }

      // 首次启动失败：清理占用，保留正常播放。
      await _cleanupFailedSessionLocked(session, startRes);
      return startRes;
    });
  }

  /// 更新已解析的真实房间信息（例如抖音 roomId 规范化）。
  void updateResolvedRoomIdentity({
    required int tileId,
    required String siteId,
    required String roomId,
    String? roomTitle,
    String? anchorName,
    String? qualityLabel,
    RecordingStreamKind? streamKind,
  }) {
    final s = _session;
    if (s == null || s.target.tileId != tileId || s.target.siteId != siteId) {
      return;
    }
    s.target = s.target.copyWith(
      roomId: roomId,
      roomTitle: roomTitle,
      anchorName: anchorName,
      qualityLabel: qualityLabel,
      streamKind: streamKind,
    );
    _emit(s, snapshot.value.state);
  }

  /// 接收已经通过全局与房间屏蔽检查的普通弹幕快照（位于去重/合并/屏幕渲染之前）。
  void onFilteredChatDanmaku({
    required int tileId,
    required String text,
    required int colorRgb,
    int? timestampSeconds,
    int mode = 1,
  }) {
    final s = _session;
    if (s == null || !s.userWantsRecording || s.target.tileId != tileId) return;
    if (s.contentMode.danmakuFormat == null) return;
    final seg = s.currentSegment;
    if (seg == null || seg.finalized) return;

    final nowMono = _monotonicNow();
    final unix = (timestampSeconds != null && timestampSeconds > 1000000000)
        ? timestampSeconds
        : _wallClock().millisecondsSinceEpoch ~/ 1000;
    final snap = RecordedDanmakuSnapshot(
      text: text,
      colorRgb: colorRgb,
      mode: mode == 5 ? 5 : 1,
      unixSeconds: unix,
      receivedMonotonic: nowMono,
    );

    if (!seg.timeline.isAnchored) {
      seg.timeline.bufferPending(snap);
      return;
    }
    final timed = seg.timeline.accept(snap);
    if (timed != null) {
      seg.danmakuWriter?.enqueue(timed);
      s.totalDanmakuCount += 1;
    }
  }

  /// 弹幕连接断开：仅更新状态提示，**不分段视频**，也不重置视频时钟。
  void onDanmakuDisconnected(int tileId) {
    final s = _session;
    if (s == null || !s.userWantsRecording || s.target.tileId != tileId) return;
    if (s.contentMode.danmakuFormat == null) return;
    s.danmakuConnected = false;
    _emit(s, snapshot.value.state);
  }

  /// 弹幕连接恢复：保持当前分段与时间基准。
  void onDanmakuReconnected(int tileId) {
    final s = _session;
    if (s == null || !s.userWantsRecording || s.target.tileId != tileId) return;
    if (s.contentMode.danmakuFormat == null) return;
    s.danmakuConnected = true;
    _emit(s, snapshot.value.state);
  }

  /// 媒体即将被替换（切清晰度、切线、手动刷新、重开流）：先封存当前段，进入等待恢复。
  Future<void> onBeforeMediaReplace(int tileId, {bool willResume = true}) {
    return _lock.synchronized(() async {
      final s = _session;
      if (s == null || !s.userWantsRecording || s.target.tileId != tileId) return;
      if (!willResume) {
        await _stopLocked(s, RecordingStopReason.roomSwitched);
        return;
      }
      if (s.currentSegment != null && !s.currentSegment!.finalized) {
        _emit(s, RecordingState.finalizing);
        await _finalizeActiveSegmentLocked(s);
      }
      if (s.userWantsRecording && identical(_session, s)) {
        _emit(s, RecordingState.waitingRecovery);
      }
    });
  }

  /// 同一房间恢复实时播放后调用：仅当仍希望录制且身份完全匹配时开启新分段。
  Future<void> onPlaybackReady({
    required int tileId,
    required String siteId,
    required String roomId,
    required bool isLive,
    required bool isRecord,
    required bool isPaused,
    RecordingStreamKind? streamKind,
    String? qualityLabel,
    int? expectedGeneration,
  }) {
    return _lock.synchronized(() async {
      final s = _session;
      if (s == null || !s.userWantsRecording) return;
      if (expectedGeneration != null && s.generation != expectedGeneration) return;
      if (s.target.tileId != tileId || s.target.siteId != siteId || s.target.roomId != roomId) {
        return;
      }
      if (!isLive || isRecord) {
        await _stopLocked(s, RecordingStopReason.streamEnded);
        return;
      }
      if (isPaused) {
        return;
      }
      if (snapshot.value.state != RecordingState.waitingRecovery) {
        return;
      }
      s.target = s.target.copyWith(
        streamKind: streamKind ?? s.target.streamKind,
        qualityLabel: qualityLabel ?? s.target.qualityLabel,
      );
      _emit(s, RecordingState.preparing);
      final res = await _startNextSegmentLocked(s);
      if (!res.ok) {
        await _finishWithErrorLocked(s, res);
      }
    });
  }

  /// 流断开/结束或系统中断暂停：一次故障最多关段一次。
  Future<void> onStreamInterrupted({
    required int tileId,
    required bool confirmedOffline,
    RecordingStopReason? terminalReason,
  }) {
    return _lock.synchronized(() async {
      final s = _session;
      if (s == null || !s.userWantsRecording || s.target.tileId != tileId) return;
      if (confirmedOffline || terminalReason != null) {
        await _stopLocked(s, terminalReason ?? RecordingStopReason.streamEnded);
        return;
      }
      if (s.currentSegment != null && !s.currentSegment!.finalized) {
        _emit(s, RecordingState.finalizing);
        await _finalizeActiveSegmentLocked(s);
      }
      if (s.userWantsRecording && identical(_session, s)) {
        _emit(s, RecordingState.waitingRecovery);
      }
    });
  }

  /// 主动停止当前录制任务（多次调用共用同一次收尾，幂等）。
  Future<RecordingSessionSnapshot> stopRecording({
    RecordingStopReason reason = RecordingStopReason.userStopped,
  }) {
    // 先在锁外立即撤销续录意图，阻止任何等待中的回调误以为任务仍活跃。
    final pendingSession = _session;
    if (pendingSession != null) {
      pendingSession.userWantsRecording = false;
    }
    return _lock.synchronized(() async {
      final s = _session;
      if (s == null) {
        return snapshot.value;
      }
      await _stopLocked(s, reason);
      return snapshot.value;
    });
  }

  Future<RecordingStartResult> _startNextSegmentLocked(_ActiveSession session) async {
    final segIndex = session.nextSegmentIndex;
    final candidates = session.target.streamKind.candidateContainers;
    final format = session.contentMode.danmakuFormat;
    final expectDanmaku = format != null;

    RecordingStartResult? lastFailure;
    for (var attempt = 0; attempt < candidates.length; attempt++) {
      if (!session.userWantsRecording || !identical(_session, session)) {
        return const RecordingStartResult(outcome: RecordingStartOutcome.cancelled, message: '录制已取消');
      }
      final container = candidates[attempt];
      final ReservedSegmentPaths paths;
      try {
        paths = await _storage.reserveSegmentPaths(
          baseDirectory: session.baseDirectory,
          siteName: session.target.siteName,
          anchorName: session.target.anchorName,
          roomId: session.target.roomId,
          taskStem: session.taskStem,
          segmentIndex: segIndex,
          container: container,
          attemptSuffix: attempt,
          danmakuFormat: format,
        );
      } catch (e) {
        return RecordingStartResult(
          outcome: RecordingStartOutcome.permissionDenied,
          message: '无法创建录制文件：$e',
        );
      }

      final timeline = session.clock.startNewSegment();
      DanmakuWriter? danmakuWriter;
      if (format != null) {
        void onError(String message) {
          if (!identical(_session, session)) return;
          session.danmakuWriteFailed = true;
          _emit(session, snapshot.value.state);
          Log.w('录制弹幕 ${format.label} 异常: $message');
        }

        danmakuWriter = switch (format) {
          DanmakuFormat.xml => DanmakuXmlWriter(
              tempPath: paths.danmakuTempPath,
              finalPath: paths.danmakuFinalPath,
              chatId: session.target.roomId,
              onError: onError,
            ),
          DanmakuFormat.ass => DanmakuAssWriter(
              tempPath: paths.danmakuTempPath,
              finalPath: paths.danmakuFinalPath,
              onError: onError,
            ),
        };
        final opened = await danmakuWriter.open();
        if (!opened) {
          session.danmakuWriteFailed = true;
          danmakuWriter = null;
        }
      }

      final activeSeg = _ActiveSegment(
        index: segIndex,
        paths: paths,
        timeline: timeline,
        startedWallClock: _wallClock(),
        danmakuWriter: danmakuWriter,
        danmakuExpected: expectDanmaku,
      );
      session.currentSegment = activeSeg;

      // 落盘最小恢复清单（不含任何敏感信息）。
      final manifestEntry = RecordingManifestSegment(
        segmentIndex: segIndex,
        containerExtension: container.extension,
        videoTempRelativePath: paths.videoTempRelative,
        videoFinalRelativePath: paths.videoFinalRelative,
        danmakuTempRelativePath: expectDanmaku ? paths.danmakuTempRelative : null,
        danmakuFinalRelativePath: expectDanmaku ? paths.danmakuFinalRelative : null,
        danmakuExpected: expectDanmaku,
        videoFinalized: false,
        danmakuFinalized: false,
        startedAtIso: activeSeg.startedWallClock.toIso8601String(),
      );
      session.manifestSegments.add(manifestEntry);
      await _persistManifest(session, closedCleanly: false);

      final result = await session.backend.startSegment(
        outputPath: paths.videoTempPath,
        container: container,
        confirmTimeout: startConfirmTimeout,
      );

      // 准备期间用户可能已经按下了停止或切房。
      if (!session.userWantsRecording || !identical(_session, session)) {
        await session.backend.stopSegment();
        session.clock.discardUnanchoredActiveSegment();
        await _cleanupUnusedAttemptFiles(activeSeg);
        session.manifestSegments.removeLast();
        session.currentSegment = null;
        return const RecordingStartResult(outcome: RecordingStartOutcome.cancelled, message: '录制已取消');
      }

      if (result.ok) {
        activeSeg.lastObservedBytes = result.observedBytes;
        final buffered = activeSeg.timeline.confirmAnchor(
          anchorTime: _monotonicNow(),
          mediaTimeSeconds: result.anchor?.preferredMediaTime,
          source: result.anchorSource,
        );
        for (final entry in buffered) {
          activeSeg.danmakuWriter?.enqueue(entry);
          session.totalDanmakuCount += 1;
        }
        session.nextSegmentIndex = segIndex + 1;
        _emit(session, RecordingState.recording);
        return RecordingStartResult(
          outcome: RecordingStartOutcome.started,
          container: container,
          message: '已开始录制（${container.label}）',
        );
      }

      // 失败：释放本次临时文件并决定是否回退备用容器。
      session.clock.discardUnanchoredActiveSegment();
      await _cleanupUnusedAttemptFiles(activeSeg);
      session.manifestSegments.removeLast();
      session.currentSegment = null;

      final kind = result.failureKind ?? RecordingFailureKind.ioError;
      if (kind == RecordingFailureKind.permissionDenied) {
        return RecordingStartResult(
          outcome: RecordingStartOutcome.permissionDenied,
          message: result.message ?? '没有写入权限，请更换保存目录',
        );
      }
      if (kind == RecordingFailureKind.diskFull) {
        return RecordingStartResult(
          outcome: RecordingStartOutcome.storageLow,
          message: result.message ?? '磁盘空间不足',
        );
      }
      if (kind == RecordingFailureKind.backendMissingMuxer) {
        return RecordingStartResult(
          outcome: RecordingStartOutcome.unsupportedBackend,
          message: result.message ?? '当前播放内核未包含录制封装器（MKV/FLV/TS）',
        );
      }
      if (kind != RecordingFailureKind.unsupportedContainer) {
        lastFailure = RecordingStartResult(
          outcome: RecordingStartOutcome.failed,
          message: result.message ?? '录制启动失败',
        );
        break;
      }
      // 明确是封装格式兼容问题：记录失败原因，继续尝试下一个备用容器。
      lastFailure = RecordingStartResult(
        outcome: RecordingStartOutcome.unsupportedBackend,
        message: '当前播放内核不支持 ${container.label} 封装（${result.message ?? 'Output format not found'}）',
      );
    }

    return lastFailure ??
        const RecordingStartResult(
          outcome: RecordingStartOutcome.unsupportedBackend,
          message: '当前播放内核未包含可用的录制封装器（MKV/FLV/TS）',
        );
  }

  Future<void> _cleanupUnusedAttemptFiles(_ActiveSegment seg) async {
    try {
      await seg.danmakuWriter?.finalize(renameToFinal: false);
    } catch (_) {}
    final candidates = <String>[
      seg.paths.videoTempPath,
      if (seg.danmakuExpected || seg.danmakuWriter != null) seg.paths.danmakuTempPath,
    ];
    for (final path in candidates) {
      try {
        final f = File(path);
        if (await f.exists() && await f.length() < kRecordingMinValidVideoBytes) {
          await f.delete();
        }
      } catch (_) {}
    }
  }

  Future<void> _stopLocked(_ActiveSession session, RecordingStopReason reason) async {
    session.userWantsRecording = false;
    _stopMonitor();
    _emit(session, RecordingState.finalizing);

    if (session.currentSegment != null && !session.currentSegment!.finalized) {
      await _finalizeActiveSegmentLocked(session);
    } else {
      await session.backend.clearTarget();
    }

    await _persistManifest(session, closedCleanly: true);
    await session.eventSub?.cancel();
    session.eventSub = null;
    session.backend.dispose();

    final finalSnapshot = _buildSnapshot(
      session,
      RecordingState.idle,
      stopReason: reason,
    );
    _session = null;
    snapshot.value = finalSnapshot;
    onTaskCompleted?.call(finalSnapshot);
  }

  Future<void> _cleanupFailedSessionLocked(_ActiveSession session, RecordingStartResult failure) async {
    session.userWantsRecording = false;
    _stopMonitor();
    await session.backend.clearTarget();
    await _persistManifest(session, closedCleanly: true);
    await session.eventSub?.cancel();
    session.eventSub = null;
    session.backend.dispose();

    final finalSnapshot = RecordingSessionSnapshot(
      state: RecordingState.failed,
      target: session.target,
      contentMode: session.contentMode,
      outputDirectory: session.baseDirectory,
      completedSegments: List.unmodifiable(session.completedSegments),
      lastStopReason: failure.outcome == RecordingStartOutcome.unsupportedBackend
          ? RecordingStopReason.backendUnsupported
          : RecordingStopReason.startFailed,
      lastError: failure.message,
    );
    _session = null;
    snapshot.value = finalSnapshot;
    if (session.completedSegments.isNotEmpty) {
      onTaskCompleted?.call(finalSnapshot);
    }
  }

  Future<void> _finishWithErrorLocked(_ActiveSession session, RecordingStartResult failure) async {
    await _cleanupFailedSessionLocked(session, failure);
  }

  Future<void> _finalizeActiveSegmentLocked(_ActiveSession session) async {
    final seg = session.currentSegment;
    if (seg == null || seg.finalized) return;
    seg.finalized = true;

    // 先冻结弹幕时间轴，再停内核写入，确保停止后不再向本段弹幕文件追加任何消息。
    final segDuration = session.clock.finishActiveSegment();
    await session.backend.stopSegment();

    // 校验视频文件并按非覆盖规则改名。
    final videoCheck = await _storage.validateVideoFile(seg.paths.videoTempPath, seg.paths.container);
    var videoFinalized = false;
    var finalVideoPath = seg.paths.videoTempPath;
    String? errorMsg;

    if (videoCheck.valid) {
      final target = File(seg.paths.videoFinalPath);
      if (!await target.exists()) {
        await File(seg.paths.videoTempPath).rename(seg.paths.videoFinalPath);
        finalVideoPath = seg.paths.videoFinalPath;
        videoFinalized = true;
      } else {
        errorMsg = '目标录像文件已存在，已保留临时文件';
      }
    } else {
      errorMsg = videoCheck.reason;
    }

    // 收尾弹幕文件（仅在选择了「视频和弹幕」时存在）。
    final expectDanmaku = session.contentMode.danmakuFormat != null;
    var danmakuOk = false;
    var danmakuCount = 0;
    String? finalDanmakuPath;
    final writer = seg.danmakuWriter;
    if (writer != null) {
      danmakuOk = await writer.finalize();
      danmakuCount = writer.writtenCount;
      finalDanmakuPath = danmakuOk ? seg.paths.danmakuFinalPath : seg.paths.danmakuTempPath;
      if (!danmakuOk) session.danmakuWriteFailed = true;
    }

    final result = RecordingSegmentResult(
      taskId: session.taskId,
      segmentIndex: seg.index,
      siteName: session.target.siteName,
      anchorName: session.target.displayAnchor,
      roomTitle: session.target.displayTitle,
      container: seg.paths.container,
      videoPath: finalVideoPath,
      videoTempPath: videoFinalized ? null : seg.paths.videoTempPath,
      danmakuPath: expectDanmaku ? finalDanmakuPath : null,
      danmakuTempPath: expectDanmaku && !danmakuOk ? seg.paths.danmakuTempPath : null,
      danmakuCount: danmakuCount,
      danmakuExpected: expectDanmaku,
      danmakuOk: danmakuOk,
      startedAt: seg.startedWallClock,
      endedAt: _wallClock(),
      duration: segDuration,
      videoBytes: videoCheck.bytes,
      videoOk: videoCheck.valid && videoFinalized,
      anchorSource: seg.timeline.anchorSource,
      errorMessage: errorMsg,
    );

    session.completedSegments.add(result);
    if (result.videoOk || result.hasPairedDanmaku) {
      savedSegments.insert(0, result);
    }

    final idx = session.manifestSegments.indexWhere((m) => m.segmentIndex == seg.index);
    if (idx >= 0) {
      session.manifestSegments[idx] = session.manifestSegments[idx].copyWith(
        videoFinalized: videoFinalized,
        danmakuFinalized: danmakuOk,
        videoBytes: videoCheck.bytes,
        danmakuCount: danmakuCount,
        durationMs: segDuration.inMilliseconds,
      );
    }
    await _persistManifest(session, closedCleanly: false);
    session.currentSegment = null;
  }

  Future<void> _persistManifest(_ActiveSession session, {required bool closedCleanly}) async {
    try {
      await _recovery.saveManifest(
        RecordingTaskManifest(
          taskId: session.taskId,
          baseDirectory: session.baseDirectory,
          siteName: session.target.siteName,
          anchorName: session.target.displayAnchor,
          roomTitle: session.target.displayTitle,
          closedCleanly: closedCleanly,
          recoveryScanned: false,
          segments: List.unmodifiable(session.manifestSegments),
        ),
      );
    } catch (e) {
      Log.w('保存录制恢复清单失败: $e');
    }
  }

  Future<void> _handleBackendEvent(_ActiveSession session, RecordingBackendEvent event) async {
    if (!identical(_session, session) || !session.userWantsRecording) return;
    if (snapshot.value.state != RecordingState.recording) return;
    await _lock.synchronized(() async {
      if (!identical(_session, session) || !session.userWantsRecording) return;
      if (snapshot.value.state != RecordingState.recording) return;
      if (event.kind == RecordingFailureKind.diskFull) {
        await _stopLocked(session, RecordingStopReason.storageLow);
      } else {
        await _stopLocked(session, RecordingStopReason.writeError);
      }
    });
  }

  void _startMonitor() {
    _monitorTimer?.cancel();
    _monitorTickCount = 0;
    _monitorTimer = Timer.periodic(monitorInterval, (_) {
      unawaited(_monitorTick());
    });
  }

  void _stopMonitor() {
    _monitorTimer?.cancel();
    _monitorTimer = null;
  }

  int _monitorTickCount = 0;

  /// 定时刷新有效时长、当前文件大小与剩余磁盘空间（磁盘空间每 15 tick 探测一次，避免每秒 fork `df`）。
  Future<void> _monitorTick() async {
    final s = _session;
    if (s == null || !s.userWantsRecording) return;

    final seg = s.currentSegment;
    if (seg != null && !seg.finalized && snapshot.value.state == RecordingState.recording) {
      final bytes = await s.backend.probeFileSize(seg.paths.videoTempPath);
      if (!identical(_session, s) || !s.userWantsRecording) return;
      if (bytes > seg.lastObservedBytes) {
        seg.lastObservedBytes = bytes;
        seg.stalledTicks = 0;
      } else {
        seg.stalledTicks += 1;
      }
      final shouldProbeSpace = _monitorTickCount % 15 == 0;
      _monitorTickCount += 1;
      if (shouldProbeSpace) {
        final freeBytes = await _storage.getFreeSpaceBytes(s.baseDirectory);
        if (!identical(_session, s) || !s.userWantsRecording) return;
        if (freeBytes != null) {
          if (freeBytes <= spaceStopBytes) {
            await stopRecording(reason: RecordingStopReason.storageLow);
            return;
          }
          if (freeBytes <= spaceWarnBytes && s.storageWarning == null) {
            s.storageWarning = '可用空间较低（${formatRecordingBytes(freeBytes)}）';
            onSpaceWarning?.call(s.storageWarning!);
          }
        }
      }
      if (!identical(_session, s) || !s.userWantsRecording) return;
      _emit(s, RecordingState.recording);
    } else if (snapshot.value.state == RecordingState.waitingRecovery) {
      _emit(s, RecordingState.waitingRecovery);
    }
  }

  DanmakuRecordingHealth _danmakuHealthFor(_ActiveSession session) {
    if (session.contentMode == RecordingContentMode.videoOnly) {
      return DanmakuRecordingHealth.disabled;
    }
    if (session.danmakuWriteFailed) {
      return DanmakuRecordingHealth.writeError;
    }
    if (!session.danmakuConnected) {
      return DanmakuRecordingHealth.disconnected;
    }
    return DanmakuRecordingHealth.healthy;
  }

  RecordingSessionSnapshot _buildSnapshot(
    _ActiveSession session,
    RecordingState state, {
    RecordingStopReason? stopReason,
    String? error,
  }) {
    final seg = session.currentSegment;
    return RecordingSessionSnapshot(
      state: state,
      target: session.target,
      contentMode: session.contentMode,
      outputDirectory: session.baseDirectory,
      segmentIndex: seg?.index ?? session.completedSegments.length,
      elapsed: session.clock.totalElapsed,
      currentSegmentElapsed: session.clock.currentSegmentElapsed,
      currentSegmentBytes: seg?.lastObservedBytes ?? 0,
      danmakuHealth: _danmakuHealthFor(session),
      danmakuCount: session.totalDanmakuCount,
      container: seg?.paths.container ??
          (session.completedSegments.isNotEmpty ? session.completedSegments.last.container : null),
      completedSegments: List.unmodifiable(session.completedSegments),
      lastStopReason: stopReason,
      lastError: error,
      storageWarning: session.storageWarning,
      anchorSource: seg?.timeline.anchorSource,
    );
  }

  void _emit(_ActiveSession session, RecordingState nextState) {
    if (!identical(_session, session)) return;
    snapshot.value = _buildSnapshot(session, nextState);
  }

  @override
  void onClose() {
    _stopMonitor();
    final s = _session;
    if (s != null) {
      s.eventSub?.cancel();
      s.backend.dispose();
    }
    super.onClose();
  }
}
