import 'dart:convert';
import 'dart:math' as math;

import 'package:simple_live_app/services/recording/danmaku_writer.dart';
import 'package:simple_live_app/services/recording/recording_timeline.dart';

const _eventFormat = 'Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text';

const kDanmakuAssHeader = '''[Script Info]
ScriptType: v4.00+
PlayResX: 1280
PlayResY: 720
WrapStyle: 2
ScaledBorderAndShadow: yes

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Default,Arial,36,&H00FFFFFF,&H00FFFFFF,&H00000000,&H80000000,0,0,0,0,100,100,0,0,1,2,0,7,0,0,0,1

[Events]
$_eventFormat
''';

String _time(int centiseconds) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${centiseconds ~/ 360000}:${two(centiseconds ~/ 6000 % 60)}:'
      '${two(centiseconds ~/ 100 % 60)}.${two(centiseconds % 100)}';
}

String _bgr(int rgb) {
  final bgr = ((rgb & 0xff) << 16) | (rgb & 0xff00) | ((rgb >> 16) & 0xff);
  return bgr.toRadixString(16).padLeft(6, '0').toUpperCase();
}

final _controls = RegExp(r'[\x00-\x1f\x7f-\x9f\u2028\u2029]+');
final _assEscape = RegExp(r'\\(?=[Nnh])');

/// 一条消息只能生成一行。避免聊天文本注入覆盖标签、换行或伪造事件。
String _plainText(String text) =>
    text.replaceAll(_controls, ' ').replaceAll('{', '｛').replaceAll('}', '｝').replaceAll(_assEscape, '＼');

class DanmakuAssWriter extends DanmakuWriter {
  DanmakuAssWriter({
    required super.tempPath,
    required super.finalPath,
    super.flushBatchSize,
    super.onError,
  });

  @override
  String get header => kDanmakuAssHeader;

  // 两行顶部留言，其余轨道匀速滚动。消息密集时复用最早空闲的轨道，保留每条消息的原始时间。
  final _top = List<int>.filled(2, 0);
  final _scroll = List<int>.filled(14, 0);

  int _takeRow(List<int> rows, int availableAt) {
    final index = rows.indexOf(rows.reduce(math.min));
    rows[index] = availableAt;
    return index;
  }

  @override
  String formatEntry(TimedDanmakuEntry entry) {
    final start = (entry.relativeSeconds * 100).round();
    final text = _plainText(entry.text);
    final int end;
    final String position;
    if (entry.mode == 5) {
      end = start + 500;
      final y = 8 + _takeRow(_top, end) * 44;
      position = '\\an8\\pos(640,$y)';
    } else {
      // 基于 36px 字号估算全角、半角字宽，文本尾部进入画面后可再次使用该轨道。
      final width = text.runes.fold<int>(24, (sum, rune) => sum + (rune < 128 ? 23 : 38));
      const speed = 240; // 脚本坐标像素/秒
      final next = start + ((width + 24) * 100 / speed).ceil();
      final y = 8 + (_top.length + _takeRow(_scroll, next)) * 44;
      end = start + ((1280 + width) * 100 / speed).ceil();
      position = '\\an7\\move(1280,$y,-$width,$y)';
    }
    final tags = '{$position\\1c&H${_bgr(entry.colorRgb)}&}';
    return 'Dialogue: 0,${_time(start)},${_time(end)},Default,,0,0,0,,$tags$text\n';
  }

  @override
  bool validate(String content) => validateDanmakuAssContent(content);
}

final _event = RegExp(
  r'^Dialogue: 0,\d+:[0-5]\d:[0-5]\d\.\d{2},\d+:[0-5]\d:[0-5]\d\.\d{2},Default,,0,0,0,,'
  r'\{\\an[78]\\(?:move|pos)\([0-9,-]+\)\\1c&H[0-9A-F]{6}&\}[^{}\r\n]*$',
);

/// 只校验本应用写出的 ASS。每条完整事件都以换行符结束，空弹幕文件也合法。
bool validateDanmakuAssContent(String content) {
  if (!content.startsWith(kDanmakuAssHeader) || !content.endsWith('\n')) return false;
  // 惰性遍历，避免长录像收尾时再复制整段正文及所有事件行。
  return LineSplitter.split(content, kDanmakuAssHeader.length).every(_event.hasMatch);
}

String? salvageDanmakuAssContent(String raw) {
  if (!raw.startsWith(kDanmakuAssHeader)) return null;
  final result = StringBuffer(kDanmakuAssHeader);
  // 最后一行可能截断在 UTF-8 字符或正文中间，只保留已写完的行。
  final end = raw.lastIndexOf('\n') + 1;
  for (final line in LineSplitter.split(raw, kDanmakuAssHeader.length, end)) {
    if (_event.hasMatch(line)) result.writeln(line);
  }
  return result.toString();
}
