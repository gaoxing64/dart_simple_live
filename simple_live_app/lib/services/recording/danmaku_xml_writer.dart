/// B 站兼容弹幕 XML 增量写入器与损坏副本恢复工具。
///
/// 格式与字段顺序对齐 `Danmaku2ASS` 的 Bilibili XML 解析实现：
/// ```xml
/// <?xml version="1.0" encoding="UTF-8"?>
/// <i>
///   <chatserver>Golive</chatserver>
///   <chatid>123456</chatid>
///   <source>Golive</source>
///   <d p="1.235,1,25,16777215,1798115416,0,0,1">来了来了</d>
/// </i>
/// ```
/// `p` 字段顺序：相对秒数(三位小数),模式(1/5),字号(25),RGB十进制颜色,Unix秒,池(0),匿名发送者(0),本段序号(从1递增)。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:simple_live_app/services/recording/recording_timeline.dart';

/// 剔除 XML 1.0 非法控制字符，保留合法 Unicode（含 emoji / 增补平面字符）及 `\t\n\r`。
String sanitizeXmlText(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    final valid = rune == 0x9 ||
        rune == 0xA ||
        rune == 0xD ||
        (rune >= 0x20 && rune <= 0xD7FF) ||
        (rune >= 0xE000 && rune <= 0xFFFD) ||
        (rune >= 0x10000 && rune <= 0x10FFFF);
    if (valid) {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

/// 转义 XML 文本与属性值中的保留字符。
String escapeXml(String input) {
  final cleaned = sanitizeXmlText(input);
  return cleaned
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}

/// 反转义 XML 实体（供严格校验与单元测试读取）。
String unescapeXml(String input) {
  return input
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');
}

/// 格式化单条 `<d p="...">...</d>` 节点。
String formatDanmakuXmlNode(TimedDanmakuEntry entry) {
  final rel =
      (entry.relativeSeconds.isFinite && entry.relativeSeconds >= 0 ? entry.relativeSeconds : 0.0).toStringAsFixed(3);
  final mode = entry.mode == 5 ? 5 : 1;
  final color = entry.colorRgb.clamp(0, 0xFFFFFF);
  final seq = entry.sequence < 1 ? 1 : entry.sequence;
  final pAttr = '$rel,$mode,${entry.fontSize},$color,${entry.unixSeconds},0,0,$seq';
  final text = escapeXml(entry.text);
  return '  <d p="$pAttr">$text</d>\n';
}

/// 构造 XML 文件头。
String buildDanmakuXmlHeader({required String chatId}) {
  final safeChatId = escapeXml(chatId.trim().isEmpty ? '0' : chatId.trim());
  return '<?xml version="1.0" encoding="UTF-8"?>\n'
      '<i>\n'
      '  <chatserver>Golive</chatserver>\n'
      '  <chatid>$safeChatId</chatid>\n'
      '  <source>Golive</source>\n';
}

const String kDanmakuXmlFooter = '</i>\n';

/// 轻量结构校验：确认 XML 声明、根标签 `<i>...</i>` 及所有 `<d p="...">...</d>` 格式合法。
bool validateDanmakuXmlContent(String content) {
  final trimmed = content.trim();
  if (!trimmed.startsWith('<?xml') || !trimmed.endsWith('</i>')) {
    return false;
  }
  final openRoot = trimmed.indexOf('<i>');
  final closeRoot = trimmed.lastIndexOf('</i>');
  if (openRoot < 0 || closeRoot <= openRoot) {
    return false;
  }
  final body = trimmed.substring(openRoot + 3, closeRoot);
  // 移除已知元信息标签后，逐条检查 <d ...>...</d> 配对与非法未转义字符。
  final strippedMeta = body
      .replaceAll(RegExp(r'<chatserver>[^<]*</chatserver>'), '')
      .replaceAll(RegExp(r'<chatid>[^<]*</chatid>'), '')
      .replaceAll(RegExp(r'<source>[^<]*</source>'), '');

  final nodePattern = RegExp(
    r'<d p="(\d+\.\d{3},(1|5),\d+,\d+,\d+,0,0,\d+)">([^<]*)</d>',
    multiLine: false,
  );
  final leftover = strippedMeta.replaceAll(nodePattern, '').trim();
  if (leftover.isNotEmpty) {
    return false;
  }
  for (final match in nodePattern.allMatches(strippedMeta)) {
    final rawText = match.group(3) ?? '';
    // 禁止裸露的 &（非合法实体）
    final badAmp = RegExp(r'&(?!(amp|lt|gt|quot|apos|#\d+|#x[0-9a-fA-F]+);)').hasMatch(rawText);
    if (badAmp) return false;
  }
  return true;
}

/// 从截断或损坏的 `.xml.part` 内容中提取全部完整 `<d ...>...</d>` 节点，生成合法恢复文本。
String? salvageDanmakuXmlContent(String raw, {String fallbackChatId = '0'}) {
  final chatIdMatch = RegExp(r'<chatid>([^<]*)</chatid>').firstMatch(raw);
  final chatId = chatIdMatch != null ? unescapeXml(chatIdMatch.group(1)!) : fallbackChatId;
  final nodePattern = RegExp(
    r'<d p="\d+\.\d{3},(1|5),\d+,\d+,\d+,0,0,\d+">[^<]*</d>',
  );
  final buffer = StringBuffer(buildDanmakuXmlHeader(chatId: chatId));
  var count = 0;
  for (final match in nodePattern.allMatches(raw)) {
    final node = match.group(0)!;
    // 跳过包含非法未转义 & 的残缺节点
    final innerStart = node.indexOf('>') + 1;
    final innerEnd = node.lastIndexOf('</d>');
    final inner = node.substring(innerStart, innerEnd);
    if (RegExp(r'&(?!(amp|lt|gt|quot|apos|#\d+|#x[0-9a-fA-F]+);)').hasMatch(inner)) {
      continue;
    }
    buffer.write('  $node\n');
    count++;
  }
  buffer.write(kDanmakuXmlFooter);
  final result = buffer.toString();
  if (!validateDanmakuXmlContent(result)) {
    return null;
  }
  // 即使原件里有 0 条完整弹幕，只要头结构完整也可恢复成合法空 XML；
  // 若连头都没有且一条弹幕都没找到，则认为无法自动恢复。
  if (count == 0 && !raw.contains('<chatserver>Golive</chatserver>')) {
    return null;
  }
  return result;
}

/// 增量弹幕 XML 写入器：有界队列 + 批量刷新 + 故障隔离（不抛出拖垮视频录制）。
class DanmakuXmlWriter {
  DanmakuXmlWriter({
    required this.tempPath,
    required this.finalPath,
    required this.chatId,
    this.maxQueueSize = 2000,
    this.flushBatchSize = 32,
    this.flushInterval = const Duration(milliseconds: 500),
    this.onError,
  });

  final String tempPath;
  final String finalPath;
  final String chatId;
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

  /// 打开 `.xml.part` 并写入 XML 声明与根节点头。
  Future<bool> open() async {
    if (_opened || _closed) return _opened && !_hasError;
    try {
      final file = File(tempPath);
      await file.parent.create(recursive: true);
      final sink = file.openWrite(mode: FileMode.write, encoding: utf8);
      sink.write(buildDanmakuXmlHeader(chatId: chatId));
      await sink.flush();
      _sink = sink;
      _opened = true;
      _flushTimer = Timer.periodic(flushInterval, (_) {
        unawaited(flush());
      });
      return true;
    } catch (e) {
      _markError('无法创建弹幕 XML: $e');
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
          buffer.write(formatDanmakuXmlNode(entry));
        }
        sink.write(buffer.toString());
        await sink.flush();
        _writtenCount += batch.length;
      } catch (e) {
        _markError('弹幕 XML 写入失败: $e');
      }
    });
    return _writeChain;
  }

  /// 收尾：刷新剩余队列、补全 `</i>`、关闭句柄、校验并原子改名至 [finalPath]。
  ///
  /// 返回 true 表示最终 `.xml` 已合法就绪；失败时保留 `.xml.part` 供恢复逻辑处理。
  Future<bool> finalize({bool renameToFinal = true}) async {
    if (_closed) {
      return !_hasError && await File(finalPath).exists();
    }
    _flushTimer?.cancel();
    _flushTimer = null;

    if (!_hasError && _queue.isNotEmpty) {
      await flush();
    }
    _closed = true;

    final sink = _sink;
    _sink = null;
    if (sink == null) {
      return false;
    }

    try {
      if (!_hasError) {
        sink.write(kDanmakuXmlFooter);
        await sink.flush();
      }
      await sink.close();
    } catch (e) {
      _markError('弹幕 XML 关闭失败: $e');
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
      if (!validateDanmakuXmlContent(content)) {
        _markError('弹幕 XML 结构校验未通过');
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
      _markError('弹幕 XML 收尾改名失败: $e');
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
