import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/services/recording/danmaku_ass_writer.dart';
import 'package:simple_live_app/services/recording/recording_timeline.dart';

TimedDanmakuEntry _entry(String text, {double seconds = 1.236, int mode = 1, int rgb = 0x123456}) {
  return TimedDanmakuEntry(
    relativeSeconds: seconds,
    mode: mode,
    fontSize: 25,
    colorRgb: rgb,
    unixSeconds: 0,
    sequence: 1,
    text: text,
  );
}

void main() {
  late Directory dir;
  late File file;
  late DanmakuAssWriter writer;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('golive_ass_');
    file = File('${dir.path}/sample.ass');
    writer = DanmakuAssWriter(tempPath: '${file.path}.part', finalPath: file.path, flushBatchSize: 2);
    expect(await writer.open(), isTrue);
  });

  tearDown(() async {
    await writer.finalize();
    await dir.delete(recursive: true);
  });

  test('空弹幕也保留可加载的字幕头', () async {
    expect(await writer.finalize(), isTrue);
    expect(await file.readAsString(), kDanmakuAssHeader);
    expect(validateDanmakuAssContent(''), isFalse);
    expect(salvageDanmakuAssContent('unrelated text'), isNull);
  });

  test('整批入队后立即关闭仍保留重复弹幕，分配不同轨道并换算时间和 BGR 颜色', () async {
    writer.enqueue(_entry('直播 😀'));
    writer.enqueue(_entry('直播 😀'));
    expect(await writer.finalize(), isTrue);
    expect(writer.writtenCount, 2);
    final lines = (await file.readAsLines()).where((line) => line.startsWith('Dialogue: ')).toList();
    expect(lines, hasLength(2));
    expect(lines.first, startsWith('Dialogue: 0,0:00:01.24,'));
    expect(lines.first, contains(r'\move(1280,'));
    expect(lines.first, endsWith(r'\1c&H563412&}直播 😀'));
    expect(lines.first, isNot(lines.last));
    expect(await File(writer.tempPath).exists(), isFalse);
  });

  test('顶部留言居中且跨小时进位，文本无法注入 ASS 标签或第二条事件', () async {
    writer.enqueue(_entry(
      r'{\pos(0,0)}A,B\N' '\r\nDialogue: 1,\x00尾',
      seconds: 3599.999,
      mode: 5,
      rgb: 0xFF0000,
    ));
    expect(await writer.finalize(), isTrue);
    final ass = await file.readAsString();
    expect(ass, contains('Dialogue: 0,1:00:00.00,1:00:05.00,'));
    expect(ass, contains(r'{\an8\pos(640,8)\1c&H0000FF&}'));
    expect(ass, isNot(contains(r'{\pos(0,0)}')));
    expect(ass, isNot(contains(r'\N')));
    expect(ass, contains('A,B'));
    expect(ass, isNot(contains('\x00')));
    expect(RegExp(r'^Dialogue:', multiLine: true).allMatches(ass), hasLength(1));
  });
}
