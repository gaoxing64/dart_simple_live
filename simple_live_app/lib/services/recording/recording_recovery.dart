/// 录制任务恢复清单持久化与幂等启动扫描。
///
/// 设计约束（见计划第 6 节）：
/// - 只在本地保存恢复所需最小元数据（任务 ID、相对路径、段号、完成状态），
///   绝不保存直播直链、请求头、Cookie、登录凭据或弹幕正文。
/// - 下次启动只扫描本功能创建的未完成任务清单。
/// - 损坏的弹幕文件 在**副本**上恢复（保留原件不删除），重新校验通过后才标为已恢复。
/// - 视频与弹幕文件 两次改名之间中断时，能识别已完成的一半并仅补全另一半。
/// - 重复扫描幂等：不会重复创建恢复文件。
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:simple_live_app/services/recording/danmaku_ass_writer.dart';
import 'package:simple_live_app/services/recording/danmaku_xml_writer.dart';
import 'package:simple_live_app/services/recording/recording_models.dart';
import 'package:simple_live_app/services/recording/recording_storage.dart';

/// 单个任务恢复扫描的摘要结果。
class RecordingRecoveryReport {
  const RecordingRecoveryReport({
    required this.taskId,
    required this.recoveredSegments,
    required this.partialSegments,
    required this.failedSegments,
  });

  final String taskId;
  final List<RecordingSegmentResult> recoveredSegments;
  final int partialSegments;
  final int failedSegments;

  bool get hasAny => recoveredSegments.isNotEmpty || partialSegments > 0 || failedSegments > 0;
}

/// 录制恢复管理器。
class RecordingRecovery {
  RecordingRecovery({
    RecordingStorage? storage,
    Future<String> Function()? manifestRootResolver,
  })  : _storage = storage ?? RecordingStorage(),
        _manifestRootResolver = manifestRootResolver ?? _defaultManifestRoot;

  final RecordingStorage _storage;
  final Future<String> Function() _manifestRootResolver;

  static Future<String> _defaultManifestRoot() async {
    final support = await getApplicationSupportDirectory();
    return p.join(support.path, 'recording_manifests');
  }

  Future<Directory> _manifestDir() async {
    final root = await _manifestRootResolver();
    final dir = Directory(root);
    await dir.create(recursive: true);
    return dir;
  }

  Future<File> _manifestFile(String taskId) async {
    final dir = await _manifestDir();
    final safeId = sanitizeRecordingPathSegment(taskId, fallback: 'task', maxRunes: 64);
    return File(p.join(dir.path, '$safeId.json'));
  }

  /// 持久化任务清单（原子写临时文件再改名，避免清单自身半截写入）。
  Future<void> saveManifest(RecordingTaskManifest manifest) async {
    final file = await _manifestFile(manifest.taskId);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(manifest.toJson()), encoding: utf8, flush: true);
    if (await file.exists()) {
      await file.delete();
    }
    await tmp.rename(file.path);
  }

  /// 读取全部本地清单。
  Future<List<RecordingTaskManifest>> loadAllManifests() async {
    final dir = await _manifestDir();
    if (!await dir.exists()) return const [];
    final results = <RecordingTaskManifest>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        final raw = await entity.readAsString(encoding: utf8);
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final parsed = RecordingTaskManifest.fromJson(decoded.cast<String, dynamic>());
          if (parsed != null) results.add(parsed);
        }
      } catch (_) {
        // 损坏清单不崩启动，保留现场供排查。
      }
    }
    return results;
  }

  /// 扫描所有未干净关闭且尚未恢复扫描的任务（幂等）。
  Future<List<RecordingRecoveryReport>> scanIncompleteTasks() async {
    final manifests = await loadAllManifests();
    final reports = <RecordingRecoveryReport>[];

    for (final manifest in manifests) {
      if (manifest.closedCleanly || manifest.recoveryScanned) {
        continue;
      }

      final recoveredResults = <RecordingSegmentResult>[];
      final updatedSegments = <RecordingManifestSegment>[];
      var partial = 0;
      var failed = 0;

      for (final seg in manifest.segments) {
        try {
          final outcome = await _recoverSegment(manifest, seg);
          updatedSegments.add(outcome.segment);
          if (outcome.result != null) {
            recoveredResults.add(outcome.result!);
          }
          if (outcome.partial) partial++;
          if (outcome.failed) failed++;
        } catch (_) {
          failed++;
          // 保留原有 finalized 事实标记，避免已 rename 的视频在下一次扫描时被误判回临时态。
          updatedSegments.add(seg);
        }
      }

      final status = failed > 0
          ? 'needsManualReview'
          : partial > 0
              ? 'partial'
              : 'recovered';
      await saveManifest(
        manifest.copyWith(
          recoveryScanned: true,
          recoveryStatus: status,
          segments: updatedSegments,
        ),
      );
      final report = RecordingRecoveryReport(
        taskId: manifest.taskId,
        recoveredSegments: recoveredResults,
        partialSegments: partial,
        failedSegments: failed,
      );
      if (report.hasAny) {
        reports.add(report);
      }
    }

    return reports;
  }

  String? _safeResolvePath(String baseDir, String relativePath) {
    final normalizedBase = p.normalize(p.absolute(baseDir));
    final normalizedRel = p.normalize(relativePath);
    if (p.isAbsolute(normalizedRel) || normalizedRel == '..' || normalizedRel.startsWith('..${p.separator}')) {
      return null;
    }
    final resolved = p.normalize(p.join(normalizedBase, normalizedRel));
    if (!p.isWithin(normalizedBase, resolved) && resolved != normalizedBase) {
      return null;
    }
    return resolved;
  }

  Future<({RecordingManifestSegment segment, RecordingSegmentResult? result, bool partial, bool failed})>
      _recoverSegment(
    RecordingTaskManifest manifest,
    RecordingManifestSegment seg,
  ) async {
    final container = RecordingContainer.fromExtension(seg.containerExtension) ?? RecordingContainer.mkv;
    final videoTempPath = _safeResolvePath(manifest.baseDirectory, seg.videoTempRelativePath);
    final videoFinalPath = _safeResolvePath(manifest.baseDirectory, seg.videoFinalRelativePath);
    if (videoTempPath == null || videoFinalPath == null) {
      return (
        segment: seg.copyWith(videoFinalized: false, danmakuFinalized: false),
        result: null,
        partial: false,
        failed: true,
      );
    }
    final danmakuTempPath = seg.danmakuTempRelativePath != null
        ? _safeResolvePath(manifest.baseDirectory, seg.danmakuTempRelativePath!)
        : null;
    final danmakuFinalPath = seg.danmakuFinalRelativePath != null
        ? _safeResolvePath(manifest.baseDirectory, seg.danmakuFinalRelativePath!)
        : null;
    if ((seg.danmakuTempRelativePath != null && danmakuTempPath == null) ||
        (seg.danmakuFinalRelativePath != null && danmakuFinalPath == null)) {
      return (
        segment: seg.copyWith(videoFinalized: false, danmakuFinalized: false),
        result: null,
        partial: false,
        failed: true,
      );
    }

    var videoFinalized = seg.videoFinalized || await File(videoFinalPath).exists();
    var videoBytes = seg.videoBytes;
    var videoOk = false;
    String? finalVideoPath = videoFinalPath;
    String? errorMsg;

    if (videoFinalized && await File(videoFinalPath).exists()) {
      final check = await _storage.validateVideoFile(videoFinalPath, container);
      videoBytes = check.bytes;
      videoOk = check.valid;
      if (!videoOk) errorMsg = check.reason;
    } else if (await File(videoTempPath).exists()) {
      final check = await _storage.validateVideoFile(videoTempPath, container);
      videoBytes = check.bytes;
      if (check.valid) {
        // 绝不覆盖同名文件；如最终路径已存在则保留临时原件并标记需手动处理。
        if (!await File(videoFinalPath).exists()) {
          await File(videoTempPath).rename(videoFinalPath);
          videoFinalized = true;
          videoOk = true;
        } else {
          finalVideoPath = videoTempPath;
          errorMsg = '存在同名正式录像，已保留临时文件待手动处理';
        }
      } else {
        finalVideoPath = videoTempPath;
        errorMsg = check.reason ?? '未完成的录像无法自动校验';
      }
    } else {
      errorMsg = '录像文件已丢失';
    }

    var danmakuOk = false;
    String? resolvedDanmakuPath = danmakuFinalPath;
    var danmakuCount = seg.danmakuCount;

    if (seg.danmakuExpected && danmakuFinalPath != null) {
      final isAss = DanmakuFormat.fromPath(danmakuFinalPath) == DanmakuFormat.ass;
      final validate = isAss ? validateDanmakuAssContent : validateDanmakuXmlContent;
      final marker = isAss ? RegExp(r'^Dialogue: ', multiLine: true) : RegExp(r'<d p="');
      String? content;
      if (await File(danmakuFinalPath).exists()) {
        content = utf8.decode(await File(danmakuFinalPath).readAsBytes(), allowMalformed: true);
      } else if (danmakuTempPath != null && await File(danmakuTempPath).exists()) {
        // 异常退出可能截断多字节字符。恢复副本只取完整的弹幕，保留原始 .part。
        final raw = utf8.decode(await File(danmakuTempPath).readAsBytes(), allowMalformed: true);
        final salvaged =
            isAss ? salvageDanmakuAssContent(raw) : salvageDanmakuXmlContent(raw, fallbackChatId: manifest.taskId);
        resolvedDanmakuPath = danmakuTempPath;
        if (salvaged != null) {
          final targetPath = await _nonConflictingPath(danmakuFinalPath, recoveredSuffix: '_recovered');
          await File(targetPath).writeAsString(salvaged, encoding: utf8, flush: true);
          content = await File(targetPath).readAsString(encoding: utf8);
          resolvedDanmakuPath = targetPath;
        }
      }
      if (content != null && validate(content)) {
        danmakuOk = true;
        danmakuCount = marker.allMatches(content).length;
      }
    }

    final startedAt = DateTime.tryParse(seg.startedAtIso) ?? DateTime.now();
    final isPartial = (videoOk && seg.danmakuExpected && !danmakuOk) || (!videoOk && danmakuOk);
    final isFailed = !videoOk && (!seg.danmakuExpected || !danmakuOk);

    final updated = seg.copyWith(
      videoFinalized: videoFinalized,
      danmakuFinalized: danmakuOk,
      videoBytes: videoBytes,
      danmakuCount: danmakuCount,
    );

    final result = (videoBytes > 0 || danmakuOk)
        ? RecordingSegmentResult(
            taskId: manifest.taskId,
            segmentIndex: seg.segmentIndex,
            siteName: manifest.siteName,
            anchorName: manifest.anchorName,
            roomTitle: manifest.roomTitle,
            container: container,
            videoPath: finalVideoPath,
            videoTempPath: videoFinalized ? null : videoTempPath,
            danmakuPath: seg.danmakuExpected ? resolvedDanmakuPath : null,
            danmakuTempPath: seg.danmakuExpected ? danmakuTempPath : null,
            danmakuCount: danmakuCount,
            danmakuExpected: seg.danmakuExpected,
            danmakuOk: danmakuOk,
            startedAt: startedAt,
            endedAt: startedAt,
            duration: Duration(milliseconds: seg.durationMs),
            videoBytes: videoBytes,
            videoOk: videoOk,
            recovered: true,
            errorMessage: errorMsg,
          )
        : null;

    return (segment: updated, result: result, partial: isPartial, failed: isFailed);
  }

  Future<String> _nonConflictingPath(String preferredFinal, {required String recoveredSuffix}) async {
    if (!await File(preferredFinal).exists()) {
      return preferredFinal;
    }
    final dir = p.dirname(preferredFinal);
    final stem = p.basenameWithoutExtension(preferredFinal);
    final ext = p.extension(preferredFinal);
    for (var i = 1; i < 100; i++) {
      final suffix = i == 1 ? recoveredSuffix : '${recoveredSuffix}_$i';
      final candidate = p.join(dir, '$stem$suffix$ext');
      if (!await File(candidate).exists()) {
        return candidate;
      }
    }
    return p.join(dir, '${stem}_${DateTime.now().millisecondsSinceEpoch}$ext');
  }
}
