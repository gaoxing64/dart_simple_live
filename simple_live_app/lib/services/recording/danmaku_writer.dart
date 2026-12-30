import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:simple_live_app/services/recording/recording_timeline.dart';

/// 分段共用的弹幕写入队列。格式只决定头尾、单条消息和落盘校验。
abstract class DanmakuWriter {
  DanmakuWriter({
    required this.tempPath,
    required this.finalPath,
    this.maxQueueSize = 2000,
    this.flushBatchSize = 32,
    this.flushInterval = const Duration(milliseconds: 500),
    this.onError,
  });

  final String tempPath;
  final String finalPath;
  String get header;
  String get footer => '';
  String formatEntry(TimedDanmakuEntry entry);
  bool validate(String content);

  final int maxQueueSize;
  final int flushBatchSize;
  final Duration flushInterval;
  final void Function(String message)? onError;

  final List<TimedDanmakuEntry> _queue = [];
  IOSink? _sink;
  Timer? _flushTimer;
  Future<void> _writeChain = Future<void>.value();
  bool _opened = false;
  bool _closed = false;
  bool _hasError = false;
  int _writtenCount = 0;
  int _droppedCount = 0;
  String? _errorMessage;

  bool get isOpened => _opened;
  bool get isClosed => _closed;
  bool get hasError => _hasError;
  int get writtenCount => _writtenCount;
  int get droppedCount => _droppedCount;
  String? get errorMessage => _errorMessage;

  Future<bool> open() async {
    if (_opened || _closed) return _opened && !_hasError;
    try {
      final file = File(tempPath);
      await file.parent.create(recursive: true);
      final sink = file.openWrite(mode: FileMode.write, encoding: utf8);
      sink.write(header);
      await sink.flush();
      _sink = sink;
      _opened = true;
      _flushTimer = Timer.periodic(flushInterval, (_) {
        unawaited(flush());
      });
      return true;
    } catch (e) {
      _markError('无法创建弹幕文件: $e');
      return false;
    }
  }

  /// 入队一条已定时的弹幕（非阻塞，有界队列保护内存与播放性能）。
  void enqueue(TimedDanmakuEntry entry) {
    if (_closed || _hasError) return;
    if (_queue.length >= maxQueueSize) {
      _droppedCount += 1;
      _markError('弹幕写入队列已满，部分消息未保存');
      return;
    }
    _queue.add(entry);
    if (_queue.length >= flushBatchSize) {
      unawaited(flush());
    }
  }

  /// 批量追加写入磁盘。
  Future<void> flush() {
    if (_closed || !_opened || _hasError || _queue.isEmpty) {
      return _writeChain;
    }
    final batch = List<TimedDanmakuEntry>.from(_queue);
    _queue.clear();
    _writeChain = _writeChain.then((_) async {
      final sink = _sink;
      if (sink == null || _hasError) return;
      try {
        final buffer = StringBuffer();
        for (final entry in batch) {
          buffer.write(formatEntry(entry));
        }
        sink.write(buffer.toString());
        await sink.flush();
        _writtenCount += batch.length;
      } catch (e) {
        _markError('弹幕文件写入失败: $e');
      }
    });
    return _writeChain;
  }

  /// 收尾失败时保留临时文件供恢复。
  Future<bool> finalize({bool renameToFinal = true}) async {
    if (_closed) {
      return !_hasError && await File(finalPath).exists();
    }
    _flushTimer?.cancel();
    _flushTimer = null;

    // 即使队列恰好被整批取空，也必须等待最后一次异步写入。
    final pending = flush();
    _closed = true;
    try {
      await pending.timeout(const Duration(seconds: 5));
    } catch (e) {
      _markError('弹幕文件刷盘超时或失败: $e');
    }

    final sink = _sink;
    _sink = null;
    if (sink == null) {
      return false;
    }

    try {
      if (!_hasError) {
        sink.write(footer);
        await sink.flush();
      }
      await sink.close();
    } catch (e) {
      _markError('弹幕文件关闭失败: $e');
      return false;
    }

    if (_hasError) {
      return false;
    }

    try {
      final partFile = File(tempPath);
      if (!await partFile.exists()) {
        _markError('弹幕临时文件丢失');
        return false;
      }
      final content = await partFile.readAsString(encoding: utf8);
      if (!validate(content)) {
        _markError('弹幕文件结构校验未通过');
        return false;
      }
      if (renameToFinal) {
        // 绝不覆盖已有文件：调用方已预留无冲突路径；如仍存在则失败并保留 part。
        final target = File(finalPath);
        if (await target.exists()) {
          _markError('目标弹幕文件已存在，已保留临时文件');
          return false;
        }
        await partFile.rename(finalPath);
      }
      return true;
    } catch (e) {
      _markError('弹幕文件收尾改名失败: $e');
      return false;
    }
  }

  void _markError(String message) {
    final first = !_hasError;
    _hasError = true;
    _errorMessage ??= message;
    if (first) {
      onError?.call(message);
    }
  }
}
