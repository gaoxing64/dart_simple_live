/// 录制路径解析、安全文件名、无冲突预留、磁盘空间探测、容器校验与导出。
library;

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:simple_live_app/services/recording/recording_models.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:win32/win32.dart' as win32;

/// 初始空间提醒阈值：2 GiB。
const int kRecordingSpaceWarnBytes = 2 * 1024 * 1024 * 1024;

/// 初始空间不足主动收尾阈值：500 MiB。
const int kRecordingSpaceStopBytes = 500 * 1024 * 1024;

/// 确认有效写入的最小字节数（避免把空文件或纯容器头误判为成功）。
const int kRecordingMinValidVideoBytes = 16 * 1024;

const Set<String> _kWindowsReservedNames = {
  'CON',
  'PRN',
  'AUX',
  'NUL',
  'COM1',
  'COM2',
  'COM3',
  'COM4',
  'COM5',
  'COM6',
  'COM7',
  'COM8',
  'COM9',
  'LPT1',
  'LPT2',
  'LPT3',
  'LPT4',
  'LPT5',
  'LPT6',
  'LPT7',
  'LPT8',
  'LPT9',
};

/// 清理单个路径段中的非法字符、保留名、首尾点与过长内容。
String sanitizeRecordingPathSegment(
  String raw, {
  required String fallback,
  int maxRunes = 48,
}) {
  final cleaned = raw
      .replaceAll(RegExp(r'[\x00-\x1F\x7F<>:"/\\|?*]'), '_')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAll(RegExp(r'[. ]+$'), '')
      .replaceAll(RegExp(r'^[. ]+'), '');

  var result = cleaned.isEmpty ? fallback : cleaned;
  final upperBase = result.split('.').first.toUpperCase();
  if (_kWindowsReservedNames.contains(upperBase)) {
    result = '_$result';
  }
  final runes = result.runes.toList(growable: false);
  if (runes.length > maxRunes) {
    result = String.fromCharCodes(runes.take(maxRunes)).trimRight().replaceAll(RegExp(r'[. ]+$'), '');
  }
  if (result.isEmpty) {
    return fallback;
  }
  return result;
}

/// 格式化录制文件名前缀时间（`yyyy-MM-dd_HH-mm-ss`）。
String formatRecordingFileTimestamp(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final h = dt.hour.toString().padLeft(2, '0');
  final min = dt.minute.toString().padLeft(2, '0');
  final s = dt.second.toString().padLeft(2, '0');
  return '$y-$m-${d}_$h-$min-$s';
}

/// 单个分段的预留路径组（正式路径 + 独占临时路径 + 相对路径）。
class ReservedSegmentPaths {
  const ReservedSegmentPaths({
    required this.baseDirectory,
    required this.segmentDirectory,
    required this.fileStem,
    required this.container,
    required this.videoTempPath,
    required this.videoFinalPath,
    required this.danmakuTempPath,
    required this.danmakuFinalPath,
    required this.videoTempRelative,
    required this.videoFinalRelative,
    required this.danmakuTempRelative,
    required this.danmakuFinalRelative,
  });

  final String baseDirectory;
  final String segmentDirectory;
  final String fileStem;
  final RecordingContainer container;
  final String videoTempPath;
  final String videoFinalPath;
  final String danmakuTempPath;
  final String danmakuFinalPath;
  final String videoTempRelative;
  final String videoFinalRelative;
  final String danmakuTempRelative;
  final String danmakuFinalRelative;
}

/// 导出结果（移动端支持单文件或视频与弹幕成对导出）。
class RecordingExportResult {
  const RecordingExportResult({
    required this.videoExported,
    required this.danmakuExported,
    required this.cancelled,
    this.missingLabel,
    this.message,
  });

  final bool videoExported;
  final bool danmakuExported;
  final bool cancelled;
  final String? missingLabel;
  final String? message;

  bool get allOk => !cancelled && videoExported && missingLabel == null;
}

/// 录制存储管理器：目录解析、无冲突命名、空间检测、容器魔数校验、打开/导出。
class RecordingStorage {
  RecordingStorage({
    Future<int?> Function(String path)? freeSpaceProbe,
    Future<String> Function()? defaultBaseDirResolver,
  })  : _freeSpaceProbe = freeSpaceProbe ?? probeFreeDiskBytes,
        _defaultBaseDirResolver = defaultBaseDirResolver ?? resolveDefaultRecordingDirectory;

  final Future<int?> Function(String path) _freeSpaceProbe;
  final Future<String> Function() _defaultBaseDirResolver;

  /// 解析当前有效保存根目录（自定义目录非空则使用它，否则回退平台默认目录）。
  Future<String> resolveBaseDirectory(String? customDirectory) async {
    final trimmed = (customDirectory ?? '').trim();
    if (trimmed.isNotEmpty) {
      return trimmed;
    }
    return _defaultBaseDirResolver();
  }

  /// 默认目录：桌面优先「用户视频目录/Golive/Recordings」，移动端用 App 持久文档目录。
  static Future<String> resolveDefaultRecordingDirectory() async {
    if (Platform.isWindows) {
      final profile = Platform.environment['USERPROFILE'];
      if (profile != null && profile.isNotEmpty) {
        final videos = Directory(p.join(profile, 'Videos'));
        if (await videos.exists()) {
          return p.join(videos.path, 'Golive', 'Recordings');
        }
      }
    } else if (Platform.isLinux) {
      final xdgVideos = _readLinuxVideosDir();
      if (xdgVideos != null && await Directory(xdgVideos).exists()) {
        return p.join(xdgVideos, 'Golive', 'Recordings');
      }
      final home = Platform.environment['HOME'];
      if (home != null && home.isNotEmpty) {
        final videos = Directory(p.join(home, 'Videos'));
        if (await videos.exists()) {
          return p.join(videos.path, 'Golive', 'Recordings');
        }
      }
    }
    final docs = await getApplicationDocumentsDirectory();
    return p.join(docs.path, 'Golive', 'Recordings');
  }

  static String? _readLinuxVideosDir() {
    final home = Platform.environment['HOME'];
    if (home == null || home.isEmpty) return null;
    final userDirs = File(p.join(home, '.config', 'user-dirs.dirs'));
    if (!userDirs.existsSync()) return null;
    try {
      for (final line in userDirs.readAsLinesSync()) {
        final trimmed = line.trim();
        if (!trimmed.startsWith('XDG_VIDEOS_DIR=')) continue;
        var val = trimmed.substring('XDG_VIDEOS_DIR='.length).trim();
        if (val.startsWith('"') && val.endsWith('"') && val.length >= 2) {
          val = val.substring(1, val.length - 1);
        }
        return val.replaceAll(r'$HOME', home);
      }
    } catch (_) {}
    return null;
  }

  /// 检查目录可创建且可写入（通过创建并删除极小探针文件确认，绝不留下垃圾）。
  Future<({bool ok, String? error})> ensureDirectoryWritable(String baseDirectory) async {
    try {
      final dir = Directory(baseDirectory);
      await dir.create(recursive: true);
      final probe = File(p.join(dir.path, '.golive_write_probe_${DateTime.now().microsecondsSinceEpoch}'));
      await probe.writeAsString('ok', flush: true);
      if (await probe.exists()) {
        await probe.delete();
      }
      return (ok: true, error: null);
    } on FileSystemException catch (e) {
      final msg = e.osError?.message ?? e.message;
      final code = e.osError?.errorCode;
      if (Platform.isAndroid && (code == 1 || code == 13)) {
        return (
          ok: false,
          error: '保存目录不可写：$msg（请授予「所有文件访问权限」，或选择 Download / Movies 下的子目录）',
        );
      }
      return (ok: false, error: '保存目录不可写：$msg');
    } catch (e) {
      return (ok: false, error: '保存目录不可用：$e');
    }
  }

  /// 检查目录可写；首次探测失败且提供了 [requestPermission] 时，申请权限后自动重试一次。
  Future<({bool ok, String? error, bool permissionDenied})> ensureDirectoryWritableWithPermission(
    String baseDirectory, {
    Future<bool> Function()? requestPermission,
    Future<({bool ok, String? error})> Function(String path)? probe,
  }) async {
    final runProbe = probe ?? ensureDirectoryWritable;
    final first = await runProbe(baseDirectory);
    if (first.ok) {
      return (ok: true, error: null, permissionDenied: false);
    }
    if (requestPermission == null) {
      return (ok: false, error: first.error, permissionDenied: false);
    }
    final granted = await requestPermission();
    if (!granted) {
      return (ok: false, error: first.error, permissionDenied: true);
    }
    final retry = await runProbe(baseDirectory);
    return (ok: retry.ok, error: retry.error, permissionDenied: false);
  }

  /// 查询目录所在卷的可用空间（字节）；无法准确读取时返回 null，降级为写入错误监测。
  Future<int?> getFreeSpaceBytes(String directory) => _freeSpaceProbe(directory);

  /// 生成某次录制任务的无冲突目录与前缀（冲突时整组加 `_2`, `_3`, ...）。
  Future<String> reserveTaskStem({
    required String baseDirectory,
    required String siteName,
    required String anchorName,
    required String roomTitle,
    required String roomId,
    required DateTime startedAt,
  }) async {
    final safeRoom = sanitizeRecordingPathSegment(roomId, fallback: 'room', maxRunes: 24);
    final safeSite = sanitizeRecordingPathSegment(siteName, fallback: 'live', maxRunes: 24);
    final safeAnchor = sanitizeRecordingPathSegment(anchorName, fallback: safeRoom, maxRunes: 32);
    final safeTitle = sanitizeRecordingPathSegment(roomTitle, fallback: safeAnchor, maxRunes: 48);
    final segDir = Directory(p.join(baseDirectory, safeSite, safeAnchor));
    await segDir.create(recursive: true);

    final basePrefix = '${formatRecordingFileTimestamp(startedAt)}_$safeTitle';
    final existingNames = <String>{};
    await for (final entity in segDir.list(followLinks: false)) {
      existingNames.add(p.basename(entity.path).toLowerCase());
    }

    bool conflicts(String prefix) {
      final lower = prefix.toLowerCase();
      return existingNames.any((name) => name.startsWith('${lower}_'));
    }

    if (!conflicts(basePrefix)) {
      return basePrefix;
    }
    for (var suffix = 2; suffix < 1000; suffix++) {
      final candidate = '${basePrefix}_$suffix';
      if (!conflicts(candidate)) {
        return candidate;
      }
    }
    return '${basePrefix}_${startedAt.millisecondsSinceEpoch}';
  }

  /// 为指定分段和容器预留独占、无冲突的临时路径与最终路径。
  Future<ReservedSegmentPaths> reserveSegmentPaths({
    required String baseDirectory,
    required String siteName,
    required String anchorName,
    required String roomId,
    required String taskStem,
    required int segmentIndex,
    required RecordingContainer container,
    int attemptSuffix = 0,
    DanmakuFormat? danmakuFormat,
  }) async {
    final safeRoom = sanitizeRecordingPathSegment(roomId, fallback: 'room', maxRunes: 24);
    final safeSite = sanitizeRecordingPathSegment(siteName, fallback: 'live', maxRunes: 24);
    final safeAnchor = sanitizeRecordingPathSegment(anchorName, fallback: safeRoom, maxRunes: 32);
    final segDir = Directory(p.join(baseDirectory, safeSite, safeAnchor));
    await segDir.create(recursive: true);

    final segNo = segmentIndex.toString().padLeft(3, '0');
    final ext = container.extension;
    var stem = '${taskStem}_$segNo';
    if (attemptSuffix > 0) {
      stem = '${stem}_r$attemptSuffix';
    }

    // 额外保证同目录下不存在同名成品或临时文件。
    var finalStem = stem;
    for (var retry = 0; retry < 100; retry++) {
      final vTemp = p.join(segDir.path, '$finalStem.recording.$ext');
      final vFinal = p.join(segDir.path, '$finalStem.$ext');
      final danmakuFinal = p.join(segDir.path, '$finalStem.${(danmakuFormat ?? DanmakuFormat.xml).name}');
      final danmakuTemp = '$danmakuFinal.part';
      final exists = await File(vTemp).exists() ||
          await File(vFinal).exists() ||
          await File(danmakuTemp).exists() ||
          await File(danmakuFinal).exists();
      if (!exists) {
        return ReservedSegmentPaths(
          baseDirectory: baseDirectory,
          segmentDirectory: segDir.path,
          fileStem: finalStem,
          container: container,
          videoTempPath: vTemp,
          videoFinalPath: vFinal,
          danmakuTempPath: danmakuTemp,
          danmakuFinalPath: danmakuFinal,
          videoTempRelative: p.relative(vTemp, from: baseDirectory),
          videoFinalRelative: p.relative(vFinal, from: baseDirectory),
          danmakuTempRelative: p.relative(danmakuTemp, from: baseDirectory),
          danmakuFinalRelative: p.relative(danmakuFinal, from: baseDirectory),
        );
      }
      finalStem = '${stem}_${retry + 2}';
    }
    throw FileSystemException('无法预留无冲突录制文件路径', segDir.path);
  }

  /// 轻量容器有效性检查：要求文件非空、超过最小阈值，且匹配对应容器魔数。
  Future<({bool valid, int bytes, String? reason})> validateVideoFile(
    String path,
    RecordingContainer container,
  ) async {
    final file = File(path);
    if (!await file.exists()) {
      return (valid: false, bytes: 0, reason: '录像文件不存在');
    }
    final size = await file.length();
    if (size < kRecordingMinValidVideoBytes) {
      return (valid: false, bytes: size, reason: '录像文件过小（$size 字节），未捕获有效媒体数据');
    }
    RandomAccessFile? raf;
    try {
      raf = await file.open();
      final headerLen = size < 512 ? size : 512;
      final header = await raf.read(headerLen);
      final magicOk = matchesContainerMagic(header, container);
      if (!magicOk) {
        return (valid: false, bytes: size, reason: '录像文件头不符合 ${container.label} 格式');
      }
      return (valid: true, bytes: size, reason: null);
    } catch (e) {
      return (valid: false, bytes: size, reason: '无法读取录像文件：$e');
    } finally {
      await raf?.close();
    }
  }

  /// 检测文件头魔数。
  static bool matchesContainerMagic(List<int> header, RecordingContainer container) {
    return switch (container) {
      // MKV / WebM EBML header: 1A 45 DF A3
      RecordingContainer.mkv =>
        header.length >= 4 && header[0] == 0x1A && header[1] == 0x45 && header[2] == 0xDF && header[3] == 0xA3,
      // FLV signature: 'F' 'L' 'V' 0x01
      RecordingContainer.flv =>
        header.length >= 4 && header[0] == 0x46 && header[1] == 0x4C && header[2] == 0x56 && header[3] == 0x01,
      // MPEG-TS sync byte 0x47 at packet boundaries (0, 188, 376)
      RecordingContainer.ts => header.length >= 377 && header[0] == 0x47 && header[188] == 0x47 && header[376] == 0x47,
    };
  }

  /// 桌面端打开所在目录并尽量高亮选中文件。
  static Future<bool> revealInFileManager(String filePath) async {
    try {
      final file = File(filePath);
      final dirPath = await file.exists() ? file.parent.path : filePath;
      if (Platform.isWindows) {
        if (await file.exists()) {
          await Process.start('explorer.exe', ['/select,', filePath.replaceAll('/', '\\')]);
        } else {
          await Process.start('explorer.exe', [dirPath.replaceAll('/', '\\')]);
        }
        return true;
      }
      if (Platform.isMacOS) {
        if (await file.exists()) {
          await Process.start('open', ['-R', filePath]);
        } else {
          await Process.start('open', [dirPath]);
        }
        return true;
      }
      if (Platform.isLinux) {
        await Process.start('xdg-open', [dirPath]);
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// 用系统默认程序打开录像文件。
  static Future<bool> openVideoExternally(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return false;
      final uri = Uri.file(filePath);
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  /// 移动端或桌面导出单个文件（或成对导出视频和同名弹幕），取消或失败不删原件。
  Future<RecordingExportResult> exportSegment({
    required RecordingSegmentResult segment,
    bool includeDanmaku = true,
    Future<String?> Function()? pickDirectory,
    Future<bool> Function()? requestPermission,
  }) async {
    final videoFile = File(segment.videoPath);
    if (!await videoFile.exists()) {
      return const RecordingExportResult(
        videoExported: false,
        danmakuExported: false,
        cancelled: false,
        message: '原录像文件不存在',
      );
    }

    final wantDanmaku = includeDanmaku && segment.hasPairedDanmaku && segment.danmakuPath != null;
    final format = segment.danmakuFormat;
    final danmakuFile = wantDanmaku ? File(segment.danmakuPath!) : null;
    final danmakuExists = danmakuFile != null && await danmakuFile.exists();

    try {
      final dirPath = await (pickDirectory?.call() ?? FilePicker.getDirectoryPath(dialogTitle: '选择导出目录'));
      if (dirPath == null || dirPath.isEmpty) {
        return const RecordingExportResult(
          videoExported: false,
          danmakuExported: false,
          cancelled: true,
          message: '已取消导出',
        );
      }

      final writable = await ensureDirectoryWritableWithPermission(
        dirPath,
        requestPermission: requestPermission,
      );
      if (!writable.ok) {
        return RecordingExportResult(
          videoExported: false,
          danmakuExported: false,
          cancelled: false,
          message: writable.permissionDenied ? '请授予文件访问权限后重试（原文件已保留）' : '${writable.error ?? "目标目录不可写"}（原文件已保留）',
        );
      }

      final baseStem = p.basenameWithoutExtension(segment.videoPath);
      final ext = segment.container.extension;
      var targetStem = baseStem;
      String videoDest;
      String? danmakuDest;
      for (var i = 0;; i++) {
        if (i >= 1000) throw FileSystemException('无法预留无冲突导出路径', dirPath);
        videoDest = p.join(dirPath, '$targetStem.$ext');
        danmakuDest = danmakuExists ? p.join(dirPath, '$targetStem.${format!.name}') : null;
        if (!await File(videoDest).exists() && (danmakuDest == null || !await File(danmakuDest).exists())) {
          break;
        }
        targetStem = '${baseStem}_${i + 2}';
      }

      // 空间预估检查（目标卷可用空间小于文件总大小则提前提示）。
      final freeBytes = await getFreeSpaceBytes(dirPath);
      final requiredBytes = await videoFile.length() + (danmakuExists ? await danmakuFile.length() : 0);
      if (freeBytes != null && freeBytes < requiredBytes) {
        return RecordingExportResult(
          videoExported: false,
          danmakuExported: false,
          cancelled: false,
          message: '目标目录空间不足（需要 ${formatRecordingBytes(requiredBytes)}，可用 ${formatRecordingBytes(freeBytes)}）',
        );
      }

      var videoOk = false;
      var danmakuOk = false;
      String? missingLabel;
      try {
        await videoFile.copy(videoDest);
        videoOk = true;
      } catch (e) {
        return RecordingExportResult(
          videoExported: false,
          danmakuExported: false,
          cancelled: false,
          message: '视频导出失败：$e（原文件已保留）',
        );
      }

      if (danmakuExists) {
        try {
          await danmakuFile.copy(danmakuDest!);
          danmakuOk = true;
        } catch (e) {
          missingLabel = '弹幕 ${format!.label}';
          return RecordingExportResult(
            videoExported: videoOk,
            danmakuExported: false,
            cancelled: false,
            missingLabel: missingLabel,
            message: '视频已导出，但 $missingLabel 导出失败：$e（原文件已保留，可重试）',
          );
        }
      }

      return RecordingExportResult(
        videoExported: videoOk,
        danmakuExported: danmakuOk,
        cancelled: false,
        message: danmakuOk ? '已成对导出视频与同名 ${format!.label}' : '已导出视频',
      );
    } catch (e) {
      return RecordingExportResult(
        videoExported: false,
        danmakuExported: false,
        cancelled: false,
        message: '导出失败：$e（原文件已保留）',
      );
    }
  }

  /// 调用系统分享面板分享单个文件或成对文件（移动端推荐入口）。
  static Future<bool> shareSegment(RecordingSegmentResult segment, {bool includeDanmaku = true}) async {
    try {
      final files = <XFile>[];
      if (await File(segment.videoPath).exists()) {
        files.add(XFile(segment.videoPath));
      }
      if (includeDanmaku && segment.danmakuPath != null && await File(segment.danmakuPath!).exists()) {
        files.add(XFile(segment.danmakuPath!));
      }
      if (files.isEmpty) return false;
      await SharePlus.instance.share(ShareParams(files: files));
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// 读取目录所在磁盘卷可用字节数；平台或文件系统不支持时返回 null。
Future<int?> probeFreeDiskBytes(String directory) async {
  try {
    if (Platform.isWindows) {
      final dirPtr = directory.toNativeUtf16();
      final freeAvail = calloc<Uint64>();
      final totalBytes = calloc<Uint64>();
      final totalFree = calloc<Uint64>();
      try {
        final ok = win32.GetDiskFreeSpaceEx(dirPtr, freeAvail, totalBytes, totalFree);
        if (ok != 0) {
          return freeAvail.value;
        }
        return null;
      } finally {
        calloc.free(dirPtr);
        calloc.free(freeAvail);
        calloc.free(totalBytes);
        calloc.free(totalFree);
      }
    }
    if (Platform.isLinux || Platform.isMacOS || Platform.isAndroid || Platform.isIOS) {
      final res = await Process.run('df', ['-Pk', directory]);
      if (res.exitCode != 0) return null;
      final lines = (res.stdout as String).trim().split('\n');
      if (lines.length < 2) return null;
      final cols = lines.last.trim().split(RegExp(r'\s+'));
      if (cols.length < 4) return null;
      final kb = int.tryParse(cols[3]);
      return kb == null ? null : kb * 1024;
    }
    return null;
  } catch (_) {
    return null;
  }
}
