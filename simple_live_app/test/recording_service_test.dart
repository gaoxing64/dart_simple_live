import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;
import 'package:simple_live_app/services/recording/danmaku_ass_writer.dart';
import 'package:simple_live_app/services/recording/danmaku_xml_writer.dart';
import 'package:simple_live_app/services/recording/recording_backend.dart';
import 'package:simple_live_app/services/recording/recording_models.dart';
import 'package:simple_live_app/services/recording/recording_recovery.dart';
import 'package:simple_live_app/services/recording/recording_service.dart';
import 'package:simple_live_app/services/recording/recording_storage.dart';
import 'package:simple_live_app/services/recording/recording_timeline.dart';

/// 构造满足容器魔数且超过最小校验阈值的模拟媒体字节。
List<int> fakeMediaBytes(RecordingContainer container, {int size = 32 * 1024}) {
  final bytes = List<int>.filled(size, 0x11);
  switch (container) {
    case RecordingContainer.mkv:
      bytes[0] = 0x1A;
      bytes[1] = 0x45;
      bytes[2] = 0xDF;
      bytes[3] = 0xA3;
    case RecordingContainer.flv:
      bytes[0] = 0x46;
      bytes[1] = 0x4C;
      bytes[2] = 0x56;
      bytes[3] = 0x01;
    case RecordingContainer.ts:
      for (var i = 0; i < size; i += 188) {
        bytes[i] = 0x47;
      }
  }
  return bytes;
}

class _FakeBackend implements RecordingBackend {
  _FakeBackend({
    this.onStart,
  });

  final Future<RecordingBackendStartResult> Function(String outputPath, RecordingContainer container)? onStart;

  final StreamController<RecordingBackendEvent> _events = StreamController<RecordingBackendEvent>.broadcast();
  final List<(String path, RecordingContainer container)> started = [];
  int stopCount = 0;
  int clearCount = 0;
  bool disposed = false;

  void emitEvent(RecordingBackendEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  @override
  Stream<RecordingBackendEvent> get events => _events.stream;

  @override
  Future<RecordingMediaAnchor?> readMediaAnchor() async {
    return const RecordingMediaAnchor(
      timePosSeconds: 10.0,
      demuxerCacheTimeSeconds: 11.2,
      hasVideoTrack: true,
      hasAudioTrack: true,
    );
  }

  @override
  Future<RecordingBackendStartResult> startSegment({
    required String outputPath,
    required RecordingContainer container,
    Duration confirmTimeout = const Duration(seconds: 6),
  }) async {
    started.add((outputPath, container));
    if (onStart != null) {
      return onStart!(outputPath, container);
    }
    final data = fakeMediaBytes(container);
    final f = File(outputPath);
    await f.parent.create(recursive: true);
    await f.writeAsBytes(data, flush: true);
    return RecordingBackendStartResult.success(
      observedBytes: data.length,
      anchor: const RecordingMediaAnchor(
        timePosSeconds: 10.0,
        demuxerCacheTimeSeconds: 11.2,
        hasVideoTrack: true,
        hasAudioTrack: true,
      ),
      anchorSource: RecordingAnchorSource.demuxerCacheEstimate,
    );
  }

  @override
  Future<int> probeFileSize(String path) async {
    final f = File(path);
    return await f.exists() ? await f.length() : 0;
  }

  @override
  Future<void> stopSegment() async {
    stopCount++;
  }

  @override
  Future<void> clearTarget() async {
    clearCount++;
  }

  @override
  void dispose() {
    disposed = true;
    _events.close();
  }
}

RecordingStartRequest _makeRequest({
  required int tileId,
  required String roomId,
  required String anchor,
  required RecordingBackend Function() createBackend,
  RecordingContentMode contentMode = RecordingContentMode.videoAndDanmaku,
  RecordingStreamKind streamKind = RecordingStreamKind.flv,
  bool isLive = true,
  bool isRecord = false,
  bool isPaused = false,
  bool isBehindLive = false,
  bool isSeekingOrDragging = false,
  String? customOutputDirectory,
}) {
  return RecordingStartRequest(
    tileId: tileId,
    siteId: 'bilibili',
    siteName: '哔哩哔哩',
    roomId: roomId,
    roomTitle: '直播测试:标题/特殊*字符?',
    anchorName: anchor,
    qualityLabel: '原画',
    streamKind: streamKind,
    isLive: isLive,
    isRecord: isRecord,
    isPaused: isPaused,
    isBehindLive: isBehindLive,
    isSeekingOrDragging: isSeekingOrDragging,
    contentMode: contentMode,
    customOutputDirectory: customOutputDirectory,
    createBackend: createBackend,
  );
}

void main() {
  late Directory tempRoot;
  late Directory recDir;
  late Directory manifestDir;
  late Duration monoNow;
  late DateTime wallNow;
  late int? freeSpaceBytes;
  late RecordingStorage storage;
  late RecordingRecovery recovery;

  setUp(() async {
    Get.testMode = true;
    tempRoot = await Directory.systemTemp.createTemp('golive_rec_test_');
    recDir = Directory(p.join(tempRoot.path, 'recordings'))..createSync(recursive: true);
    manifestDir = Directory(p.join(tempRoot.path, 'manifests'))..createSync(recursive: true);
    monoNow = const Duration(seconds: 100);
    wallNow = DateTime(2026, 12, 24, 20, 30, 15);
    freeSpaceBytes = 10 * 1024 * 1024 * 1024; // 10 GiB
    storage = RecordingStorage(
      freeSpaceProbe: (_) async => freeSpaceBytes,
      defaultBaseDirResolver: () async => recDir.path,
    );
    recovery = RecordingRecovery(
      storage: storage,
      manifestRootResolver: () async => manifestDir.path,
    );
  });

  tearDown(() async {
    Get.reset();
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  group('mpv 日志错误分类', () {
    test('准确识别封装器缺失、空间不足与权限拒绝', () {
      expect(
        classifyMpvRecordingLog('recorder', 'error', 'Output format not found.')?.kind,
        RecordingFailureKind.unsupportedContainer,
      );
      expect(
        classifyMpvRecordingLog('lavf', 'error', 'Disabling recording.')?.kind,
        RecordingFailureKind.writeFailed,
      );
      expect(
        classifyMpvRecordingLog('recorder', 'error', 'No space left on device')?.kind,
        RecordingFailureKind.diskFull,
      );
      expect(
        classifyMpvRecordingLog('recorder', 'error', 'Permission denied')?.kind,
        RecordingFailureKind.permissionDenied,
      );
      // 与录制无关的普通播放日志应忽略。
      expect(classifyMpvRecordingLog('vd', 'error', 'Failed to initialize a decoder'), isNull);
    });
  });

  group('文件名清理与无冲突预留', () {
    test('清理非法字符、Windows 保留名与过长标题', () {
      expect(sanitizeRecordingPathSegment('A:B/C\\D*E?F"G<H>I|J', fallback: 'x'), 'A_B_C_D_E_F_G_H_I_J');
      expect(sanitizeRecordingPathSegment('CON', fallback: 'room'), '_CON');
      expect(sanitizeRecordingPathSegment('aux.txt', fallback: 'room'), '_aux.txt');
      expect(sanitizeRecordingPathSegment('   ...  ', fallback: '12345'), '12345');
      final long = '测' * 100;
      expect(sanitizeRecordingPathSegment(long, fallback: 'x', maxRunes: 48).runes.length, 48);
    });

    test('同名任务整组递增后缀，绝不覆盖已有文件', () async {
      final stem1 = await storage.reserveTaskStem(
        baseDirectory: recDir.path,
        siteName: '哔哩哔哩',
        anchorName: '主播A',
        roomTitle: '测试标题',
        roomId: '100',
        startedAt: wallNow,
      );
      final paths1 = await storage.reserveSegmentPaths(
        baseDirectory: recDir.path,
        siteName: '哔哩哔哩',
        anchorName: '主播A',
        roomId: '100',
        taskStem: stem1,
        segmentIndex: 1,
        container: RecordingContainer.mkv,
      );
      await File(paths1.videoFinalPath).writeAsBytes(fakeMediaBytes(RecordingContainer.mkv));
      final stem2 = await storage.reserveTaskStem(
        baseDirectory: recDir.path,
        siteName: '哔哩哔哩',
        anchorName: '主播A',
        roomTitle: '测试标题',
        roomId: '100',
        startedAt: wallNow,
      );
      expect(stem2, isNot(stem1));
      expect(stem2, endsWith('_2'));
    });
  });

  group('时间轴与 B 站兼容 XML', () {
    test('准备期早于起点的消息被丢弃，系统壁钟倒退不影响相对时间单调性', () {
      final timeline = SegmentTimeline(monotonicNow: () => monoNow);
      timeline.bufferPending(const RecordedDanmakuSnapshot(
        text: '开录前老消息',
        colorRgb: 0xFFFFFF,
        mode: 1,
        unixSeconds: 1798115410,
        receivedMonotonic: Duration(seconds: 95),
      ));
      timeline.bufferPending(const RecordedDanmakuSnapshot(
        text: '贴近起点消息',
        colorRgb: 0xFF0000,
        mode: 1,
        unixSeconds: 1798115415,
        receivedMonotonic: Duration(milliseconds: 99900),
      ));
      final flushed = timeline.confirmAnchor(anchorTime: const Duration(seconds: 100));
      expect(flushed.map((e) => e.text).toList(), ['贴近起点消息']);
      expect(flushed.first.relativeSeconds, 0.0);
      expect(flushed.first.sequence, 1);

      final second = timeline.accept(const RecordedDanmakuSnapshot(
        text: '时钟抖动回退',
        colorRgb: 0x00FF00,
        mode: 5,
        unixSeconds: 1798115410,
        receivedMonotonic: Duration(seconds: 98),
      ))!;
      expect(second.relativeSeconds, 0.0);
      expect(second.sequence, 2);

      final third = timeline.accept(const RecordedDanmakuSnapshot(
        text: '正常消息',
        colorRgb: 0xFFFFFF,
        mode: 1,
        unixSeconds: 1798115420,
        receivedMonotonic: Duration(milliseconds: 103568),
      ))!;
      expect(third.relativeSeconds, closeTo(3.568, 0.0001));
      expect(third.sequence, 3);
    });

    test('保留重复消息、特殊字符转义、非法控制字符剔除、emoji 与空 XML 合法性', () async {
      final part = p.join(recDir.path, 'test_001.xml.part');
      final finalXml = p.join(recDir.path, 'test_001.xml');
      final writer = DanmakuXmlWriter(
        tempPath: part,
        finalPath: finalXml,
        chatId: '123456',
      );
      expect(await writer.open(), isTrue);
      writer.enqueue(const TimedDanmakuEntry(
        relativeSeconds: 1.235,
        mode: 1,
        fontSize: 25,
        colorRgb: 16777215,
        unixSeconds: 1798115416,
        sequence: 1,
        text: '来了来了',
      ));
      writer.enqueue(const TimedDanmakuEntry(
        relativeSeconds: 1.410,
        mode: 1,
        fontSize: 25,
        colorRgb: 16777215,
        unixSeconds: 1798115416,
        sequence: 2,
        text: '来了来了',
      ));
      writer.enqueue(const TimedDanmakuEntry(
        relativeSeconds: 3.568,
        mode: 5,
        fontSize: 25,
        colorRgb: 16711680,
        unixSeconds: 1798115418,
        sequence: 3,
        text: '[SC] A & B <3 \u0007😀',
      ));
      expect(await writer.finalize(renameToFinal: true), isTrue);
      final xml = await File(finalXml).readAsString(encoding: utf8);
      expect(validateDanmakuXmlContent(xml), isTrue);
      expect(xml, contains('<chatserver>Golive</chatserver>'));
      expect(xml, contains('<chatid>123456</chatid>'));
      expect(xml, contains('<d p="1.235,1,25,16777215,1798115416,0,0,1">来了来了</d>'));
      expect(xml, contains('<d p="1.410,1,25,16777215,1798115416,0,0,2">来了来了</d>'));
      expect(xml, contains('<d p="3.568,5,25,16711680,1798115418,0,0,3">[SC] A &amp; B &lt;3 😀</d>'));
      expect(xml.contains('\u0007'), isFalse);

      // 无人发言时仍生成合法空 XML。
      final emptyPart = p.join(recDir.path, 'empty.xml.part');
      final emptyFinal = p.join(recDir.path, 'empty.xml');
      final emptyWriter = DanmakuXmlWriter(tempPath: emptyPart, finalPath: emptyFinal, chatId: '1');
      expect(await emptyWriter.open(), isTrue);
      expect(await emptyWriter.finalize(), isTrue);
      expect(validateDanmakuXmlContent(await File(emptyFinal).readAsString()), isTrue);
    });
  });

  group('RecordingService 会话状态、分段、互斥与故障隔离', () {
    test('起点检查拒绝轮播录像、暂停和回看状态', () async {
      final service = RecordingService(
        storage: storage,
        recovery: recovery,
        wallClock: () => wallNow,
        monotonicNow: () => monoNow,
        monitorInterval: const Duration(hours: 1),
      );
      expect(
        (await service.startRecording(_makeRequest(
          tileId: 1,
          roomId: '1',
          anchor: 'A',
          isRecord: true,
          createBackend: () => _FakeBackend(),
        )))
            .outcome,
        RecordingStartOutcome.notLive,
      );
      expect(
        (await service.startRecording(_makeRequest(
          tileId: 1,
          roomId: '1',
          anchor: 'A',
          isPaused: true,
          createBackend: () => _FakeBackend(),
        )))
            .outcome,
        RecordingStartOutcome.paused,
      );
      expect(
        (await service.startRecording(_makeRequest(
          tileId: 1,
          roomId: '1',
          anchor: 'A',
          isBehindLive: true,
          createBackend: () => _FakeBackend(),
        )))
            .outcome,
        RecordingStartOutcome.notAtLiveEdge,
      );
      expect(service.isActive, isFalse);
    });

    test('仅视频模式不创建 XML；单槽位互斥拒绝第二路；重复停止幂等', () async {
      final backend = _FakeBackend();
      final service = RecordingService(
        storage: storage,
        recovery: recovery,
        wallClock: () => wallNow,
        monotonicNow: () => monoNow,
        monitorInterval: const Duration(hours: 1),
      );
      final r1 = await service.startRecording(_makeRequest(
        tileId: 10,
        roomId: 'b_room',
        anchor: '主播B',
        contentMode: RecordingContentMode.videoOnly,
        createBackend: () => backend,
      ));
      expect(r1.ok, isTrue);
      expect(service.isRecordingTile(10), isTrue);
      expect(service.isRecordingTile(11), isFalse);

      // 第二路请求被拒绝且不破坏原任务。
      final r2 = await service.startRecording(_makeRequest(
        tileId: 11,
        roomId: 'a_room',
        anchor: '主播A',
        createBackend: () => _FakeBackend(),
      ));
      expect(r2.outcome, RecordingStartOutcome.busyWithOther);
      expect(r2.conflictTarget?.tileId, 10);

      // 发送弹幕不应创建 XML 或计数。
      service.onFilteredChatDanmaku(tileId: 10, text: '忽略我', colorRgb: 0xFFFFFF);
      monoNow += const Duration(seconds: 5);

      // 并发重复停止仅收尾一次。
      await Future.wait([
        service.stopRecording(reason: RecordingStopReason.userStopped),
        service.stopRecording(reason: RecordingStopReason.targetClosed),
      ]);
      expect(service.isActive, isFalse);
      expect(backend.stopCount, 1);
      expect(service.snapshot.value.completedSegments.length, 1);
      final seg = service.snapshot.value.completedSegments.single;
      expect(seg.videoOk, isTrue);
      expect(seg.danmakuExpected, isFalse);
      expect(seg.danmakuPath, isNull);
      expect(await File(seg.videoPath).exists(), isTrue);
      expect(await File(p.setExtension(seg.videoPath, '.xml')).exists(), isFalse);
      expect(await File(p.setExtension(seg.videoPath, '.ass')).exists(), isFalse);
    });

    test('ASS 在断流后保留格式、重置时钟，成对导出时避开已有字幕', () async {
      final service = RecordingService(
        storage: storage,
        recovery: recovery,
        wallClock: () => wallNow,
        monotonicNow: () => monoNow,
        monitorInterval: const Duration(hours: 1),
      );
      final result = await service.startRecording(_makeRequest(
        tileId: 2,
        roomId: '222',
        anchor: '主播B',
        contentMode: RecordingContentMode.videoAndAss,
        createBackend: () => _FakeBackend(),
      ));
      expect(result.ok, isTrue);
      monoNow += const Duration(seconds: 10);
      service.onFilteredChatDanmaku(tileId: 2, text: '第一段', colorRgb: 0xffffff);
      await service.onBeforeMediaReplace(2);
      monoNow += const Duration(seconds: 30);
      service.onFilteredChatDanmaku(tileId: 2, text: '中断期间', colorRgb: 0xffffff);
      await service.onPlaybackReady(
        tileId: 2,
        siteId: 'bilibili',
        roomId: '222',
        isLive: true,
        isRecord: false,
        isPaused: false,
      );
      monoNow += const Duration(milliseconds: 1234);
      service.onFilteredChatDanmaku(tileId: 2, text: '第二段', colorRgb: 0xff0000, mode: 5);
      await service.stopRecording();
      final segments = service.snapshot.value.completedSegments;
      expect(segments, hasLength(2));
      for (final seg in segments) {
        expect(seg.hasPairedDanmaku, isTrue);
        expect(seg.danmakuFormat, DanmakuFormat.ass);
        expect(seg.danmakuPath, p.setExtension(seg.videoPath, '.ass'));
        expect(seg.danmakuCount, 1);
        expect(await File(p.setExtension(seg.videoPath, '.xml')).exists(), isFalse);
        final content = await File(seg.danmakuPath!).readAsString();
        expect(validateDanmakuAssContent(content), isTrue);
        expect(content, isNot(contains('中断期间')));
      }
      final seg = segments.last;
      final ass = await File(seg.danmakuPath!).readAsString();
      expect(ass, contains('Dialogue: 0,0:00:01.23,0:00:06.23'));
      expect(ass, contains('第二段'));
      final output = Directory(p.join(tempRoot.path, 'export'))..createSync();
      final stem = p.join(output.path, p.basenameWithoutExtension(seg.videoPath));
      final original = await File('$stem.ass').writeAsString('existing');
      final export = await storage.exportSegment(segment: seg, pickDirectory: () async => output.path);
      expect(export.allOk, isTrue);
      expect(export.danmakuExported, isTrue);
      expect(export.message, contains('ASS'));
      expect(await original.readAsString(), 'existing');
      expect(await File('${stem}_2.mkv').exists(), isTrue);
      expect(await File('${stem}_2.ass').readAsString(), ass);
    });

    test('切流分段、断流空档不计入有效时长、等待中停止后迟到恢复不得复活任务', () async {
      final backend = _FakeBackend();
      final service = RecordingService(
        storage: storage,
        recovery: recovery,
        wallClock: () => wallNow,
        monotonicNow: () => monoNow,
        monitorInterval: const Duration(hours: 1),
      );

      final res = await service.startRecording(_makeRequest(
        tileId: 2,
        roomId: '222',
        anchor: '主播B',
        contentMode: RecordingContentMode.videoAndDanmaku,
        createBackend: () => backend,
      ));
      expect(res.ok, isTrue);

      monoNow += const Duration(seconds: 10);
      service.onFilteredChatDanmaku(tileId: 2, text: '第一段弹幕', colorRgb: 0xFFFFFF);

      // 断流：进入 waitingRecovery，15 秒中断不得计入任何分段。
      await service.onBeforeMediaReplace(2, willResume: true);
      expect(service.state, RecordingState.waitingRecovery);
      expect(service.snapshot.value.elapsed, const Duration(seconds: 10));

      monoNow += const Duration(seconds: 15);
      // 弹幕期间不应追加到旧段。
      service.onFilteredChatDanmaku(tileId: 2, text: '中断期弹幕', colorRgb: 0xFFFFFF);

      // 恢复播放 → 自动开启第 002 段并独立计时。
      await service.onPlaybackReady(
        tileId: 2,
        siteId: 'bilibili',
        roomId: '222',
        isLive: true,
        isRecord: false,
        isPaused: false,
      );
      expect(service.state, RecordingState.recording);
      expect(service.snapshot.value.segmentIndex, 2);

      monoNow += const Duration(seconds: 5);
      service.onFilteredChatDanmaku(tileId: 2, text: '第二段弹幕', colorRgb: 0xFF0000);

      // 再次断流后用户在等待中按停止。
      await service.onStreamInterrupted(tileId: 2, confirmedOffline: false);
      expect(service.state, RecordingState.waitingRecovery);
      await service.stopRecording(reason: RecordingStopReason.userStopped);
      expect(service.isActive, isFalse);

      // 迟到的旧房间或新房间恢复回调都无权复活录制。
      await service.onPlaybackReady(
        tileId: 2,
        siteId: 'bilibili',
        roomId: '222',
        isLive: true,
        isRecord: false,
        isPaused: false,
      );
      await service.onPlaybackReady(
        tileId: 2,
        siteId: 'bilibili',
        roomId: '999',
        isLive: true,
        isRecord: false,
        isPaused: false,
      );
      expect(service.isActive, isFalse);
      expect(service.snapshot.value.completedSegments.length, 2);
      expect(service.snapshot.value.elapsed, const Duration(seconds: 15));

      final seg1 = service.snapshot.value.completedSegments[0];
      final seg2 = service.snapshot.value.completedSegments[1];
      expect(seg1.duration, const Duration(seconds: 10));
      expect(seg2.duration, const Duration(seconds: 5));
      final xml1 = await File(seg1.danmakuPath!).readAsString();
      final xml2 = await File(seg2.danmakuPath!).readAsString();
      expect(xml1, contains('第一段弹幕'));
      expect(xml1, isNot(contains('中断期弹幕')));
      expect(xml1, isNot(contains('第二段弹幕')));
      expect(xml2, contains('第二段弹幕'));
      expect(xml2, contains('p="5.000,1,25,16711680,'));
    });

    test('容器封装兼容问题有限回退 MKV → FLV；全部不支持时报错且不留残余文件', () async {
      final backendFallback = _FakeBackend(
        onStart: (path, container) async {
          if (container == RecordingContainer.mkv) {
            return const RecordingBackendStartResult.failure(
              failureKind: RecordingFailureKind.unsupportedContainer,
              message: 'Output format not found',
            );
          }
          final data = fakeMediaBytes(container);
          await File(path).writeAsBytes(data, flush: true);
          return RecordingBackendStartResult.success(observedBytes: data.length);
        },
      );
      final service = RecordingService(
        storage: storage,
        recovery: recovery,
        wallClock: () => wallNow,
        monotonicNow: () => monoNow,
        monitorInterval: const Duration(hours: 1),
      );
      final okRes = await service.startRecording(_makeRequest(
        tileId: 3,
        roomId: '333',
        anchor: '回退测试',
        streamKind: RecordingStreamKind.flv,
        createBackend: () => backendFallback,
      ));
      expect(okRes.ok, isTrue);
      expect(okRes.container, RecordingContainer.flv);
      expect(backendFallback.started.map((e) => e.$2).toList(), [RecordingContainer.mkv, RecordingContainer.flv]);
      await service.stopRecording();

      // 全部容器均不支持时（对应当前未含 muxer 的 libmpv）必须诚实失败并清理占用。
      final backendNone = _FakeBackend(
        onStart: (_, __) async => const RecordingBackendStartResult.failure(
          failureKind: RecordingFailureKind.unsupportedContainer,
          message: '当前播放内核未包含所选容器的录制封装器',
        ),
      );
      final failRes = await service.startRecording(_makeRequest(
        tileId: 4,
        roomId: '444',
        anchor: '无封装器',
        streamKind: RecordingStreamKind.flv,
        createBackend: () => backendNone,
      ));
      expect(failRes.ok, isFalse);
      expect(failRes.outcome, RecordingStartOutcome.unsupportedBackend);
      expect(service.isActive, isFalse);
    });

    test('仅弹幕连接断开时不中断视频录制、不重置视频时间基准', () async {
      final backend = _FakeBackend();
      final service = RecordingService(
        storage: storage,
        recovery: recovery,
        wallClock: () => wallNow,
        monotonicNow: () => monoNow,
        monitorInterval: const Duration(hours: 1),
      );
      await service.startRecording(_makeRequest(
        tileId: 5,
        roomId: '555',
        anchor: '弹幕中断测试',
        createBackend: () => backend,
      ));
      monoNow += const Duration(seconds: 4);
      service.onDanmakuDisconnected(5);
      expect(service.state, RecordingState.recording);
      expect(service.snapshot.value.danmakuHealth, DanmakuRecordingHealth.disconnected);
      expect(service.snapshot.value.badgeLabel, contains('弹幕已断开'));

      monoNow += const Duration(seconds: 6);
      service.onDanmakuReconnected(5);
      service.onFilteredChatDanmaku(tileId: 5, text: '恢复后消息', colorRgb: 0xFFFFFF);
      await service.stopRecording();

      expect(service.snapshot.value.completedSegments.length, 1);
      final xml = await File(service.snapshot.value.completedSegments.single.danmakuPath!).readAsString();
      expect(xml, contains('p="10.000,1,25,16777215,'));
    });

    test('磁盘空间不足拒绝启动；录制中后端报 diskFull 自动保存并结束', () async {
      freeSpaceBytes = 100 * 1024 * 1024; // 100 MiB < 500 MiB
      final service = RecordingService(
        storage: storage,
        recovery: recovery,
        wallClock: () => wallNow,
        monotonicNow: () => monoNow,
        monitorInterval: const Duration(hours: 1),
      );
      final blocked = await service.startRecording(_makeRequest(
        tileId: 6,
        roomId: '666',
        anchor: '低空间',
        createBackend: () => _FakeBackend(),
      ));
      expect(blocked.outcome, RecordingStartOutcome.storageLow);

      freeSpaceBytes = 10 * 1024 * 1024 * 1024;
      final backend = _FakeBackend();
      await service.startRecording(_makeRequest(
        tileId: 6,
        roomId: '666',
        anchor: '运行中满盘',
        createBackend: () => backend,
      ));
      // 等待文件与恢复清单实际关闭，避免并行测试时固定延迟不足。
      final completed = Completer<RecordingSessionSnapshot>();
      service.onTaskCompleted = completed.complete;
      backend.emitEvent(const RecordingBackendEvent(
        kind: RecordingFailureKind.diskFull,
        message: 'No space left on device',
      ));
      await completed.future.timeout(const Duration(seconds: 5));
      expect(service.isActive, isFalse);
      expect(service.snapshot.value.lastStopReason, RecordingStopReason.storageLow);
    });
  });

  group('崩溃恢复与幂等扫描', () {
    test('ASS 只恢复完整行，截断的 UTF-8 字符不影响其他弹幕，保留临时文件', () async {
      final video = File(p.join(recDir.path, 'sample.mkv'));
      await video.writeAsBytes(fakeMediaBytes(RecordingContainer.mkv));
      final part = File(p.join(recDir.path, 'sample.ass.part'));
      const line = r'Dialogue: 0,0:00:01.00,0:00:06.00,Default,,0,0,0,,{\an8\pos(640,8)\1c&HFFFFFF&}完整消息';
      await part.writeAsBytes([...utf8.encode('$kDanmakuAssHeader$line\n$line'), 0xe4]);
      await recovery.saveManifest(RecordingTaskManifest(
        taskId: 'ass-recovery',
        baseDirectory: recDir.path,
        siteName: '哔哩哔哩',
        anchorName: '主播',
        roomTitle: '恢复',
        closedCleanly: false,
        recoveryScanned: false,
        segments: [
          RecordingManifestSegment(
            segmentIndex: 1,
            containerExtension: 'mkv',
            videoTempRelativePath: 'sample.recording.mkv',
            videoFinalRelativePath: 'sample.mkv',
            danmakuTempRelativePath: 'sample.ass.part',
            danmakuFinalRelativePath: 'sample.ass',
            danmakuExpected: true,
            videoFinalized: true,
            danmakuFinalized: false,
            startedAtIso: wallNow.toIso8601String(),
          ),
        ],
      ));
      final reports = await recovery.scanIncompleteTasks();
      final recovered = reports.single.recoveredSegments.single;
      expect(recovered.danmakuCount, 1);
      expect(recovered.hasPairedDanmaku, isTrue);
      expect(recovered.danmakuFormat, DanmakuFormat.ass);
      expect(await File(recovered.danmakuPath!).readAsString(), '$kDanmakuAssHeader$line\n');
      expect(await part.exists(), isTrue);
      expect(await recovery.scanIncompleteTasks(), isEmpty);
    });

    test('双改名中断与损坏 XML 在副本上恢复，原件不删，重复扫描不重复生成', () async {
      final segDir = Directory(p.join(recDir.path, '哔哩哔哩', '主播R'))..createSync(recursive: true);
      final vFinal = File(p.join(segDir.path, 'task_001.mkv'));
      final xPart = File(p.join(segDir.path, 'task_001.xml.part'));
      await vFinal.writeAsBytes(fakeMediaBytes(RecordingContainer.mkv));
      // 模拟半截写入且缺少 </i> 闭标签的损坏 XML。
      await xPart.writeAsString(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<i>\n'
        '  <chatserver>Golive</chatserver>\n'
        '  <chatid>777</chatid>\n'
        '  <source>Golive</source>\n'
        '  <d p="1.200,1,25,16777215,1798115416,0,0,1">完整消息</d>\n'
        '  <d p="2.500,1,25,16777215,1798115417,0,0,2">半截未闭',
        encoding: utf8,
      );

      await recovery.saveManifest(
        RecordingTaskManifest(
          taskId: 'recover_task_1',
          baseDirectory: recDir.path,
          siteName: '哔哩哔哩',
          anchorName: '主播R',
          roomTitle: '崩溃恢复测试',
          closedCleanly: false,
          recoveryScanned: false,
          segments: [
            RecordingManifestSegment(
              segmentIndex: 1,
              containerExtension: 'mkv',
              videoTempRelativePath: p.relative(p.join(segDir.path, 'task_001.recording.mkv'), from: recDir.path),
              videoFinalRelativePath: p.relative(vFinal.path, from: recDir.path),
              danmakuTempRelativePath: p.relative(xPart.path, from: recDir.path),
              danmakuFinalRelativePath: p.relative(p.join(segDir.path, 'task_001.xml'), from: recDir.path),
              danmakuExpected: true,
              videoFinalized: true,
              danmakuFinalized: false,
              startedAtIso: wallNow.toIso8601String(),
            ),
          ],
        ),
      );

      final first = await recovery.scanIncompleteTasks();
      expect(first.length, 1);
      final recovered = first.single.recoveredSegments.single;
      expect(recovered.videoOk, isTrue);
      expect(recovered.danmakuOk, isTrue);
      expect(recovered.danmakuCount, 1);
      // 原件损坏 .xml.part 未被删除！
      expect(await xPart.exists(), isTrue);
      final xmlContent = await File(recovered.danmakuPath!).readAsString(encoding: utf8);
      expect(validateDanmakuXmlContent(xmlContent), isTrue);
      expect(xmlContent, contains('完整消息'));
      expect(xmlContent, isNot(contains('半截未闭')));

      // 第二次扫描幂等：不重复报告、不重复创建文件。
      final second = await recovery.scanIncompleteTasks();
      expect(second, isEmpty);
    });
  });

  group('RecordingStorage 目录权限探测', () {
    test('首次探测成功时不触发权限申请', () async {
      final storage = RecordingStorage();
      var reqCount = 0;
      final res = await storage.ensureDirectoryWritableWithPermission(
        '/tmp/ok',
        probe: (_) async => (ok: true, error: null),
        requestPermission: () async {
          reqCount++;
          return true;
        },
      );
      expect(res.ok, isTrue);
      expect(res.permissionDenied, isFalse);
      expect(reqCount, 0);
    });

    test('首次探测失败且用户拒绝权限时标记 permissionDenied 且不重试', () async {
      final storage = RecordingStorage();
      var probeCount = 0;
      var reqCount = 0;
      final res = await storage.ensureDirectoryWritableWithPermission(
        '/storage/emulated/0/Download/Golive',
        probe: (_) async {
          probeCount++;
          return (ok: false, error: '保存目录不可写：Operation not permitted');
        },
        requestPermission: () async {
          reqCount++;
          return false;
        },
      );
      expect(res.ok, isFalse);
      expect(res.permissionDenied, isTrue);
      expect(probeCount, 1);
      expect(reqCount, 1);
    });

    test('授权后自动重试一次，成功则返回 ok', () async {
      final storage = RecordingStorage();
      var probeCount = 0;
      final res = await storage.ensureDirectoryWritableWithPermission(
        '/storage/emulated/0/Download/Golive',
        probe: (_) async {
          probeCount++;
          return probeCount == 1 ? (ok: false, error: '保存目录不可写：Operation not permitted') : (ok: true, error: null);
        },
        requestPermission: () async => true,
      );
      expect(res.ok, isTrue);
      expect(res.permissionDenied, isFalse);
      expect(probeCount, 2);
    });

    test('授权后重试仍不可写时返回 permissionDenied=false 与具体错误', () async {
      final storage = RecordingStorage();
      final res = await storage.ensureDirectoryWritableWithPermission(
        '/storage/emulated/0/Android/data/other.app',
        probe: (_) async => (ok: false, error: '保存目录不可写：Permission denied'),
        requestPermission: () async => true,
      );
      expect(res.ok, isFalse);
      expect(res.permissionDenied, isFalse);
      expect(res.error, contains('Permission denied'));
    });
  });
}
