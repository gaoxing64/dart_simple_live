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

import 'package:simple_live_app/services/recording/danmaku_writer.dart';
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

class DanmakuXmlWriter extends DanmakuWriter {
  DanmakuXmlWriter({
    required super.tempPath,
    required super.finalPath,
    required this.chatId,
    super.maxQueueSize,
    super.flushBatchSize,
    super.flushInterval,
    super.onError,
  });

  final String chatId;

  @override
  String get header => buildDanmakuXmlHeader(chatId: chatId);

  @override
  String get footer => kDanmakuXmlFooter;

  @override
  String formatEntry(TimedDanmakuEntry entry) => formatDanmakuXmlNode(entry);

  @override
  bool validate(String content) => validateDanmakuXmlContent(content);
}
