import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livecore/livecore.dart';
import 'package:simple_live_app/modules/live_room/danmaku_content.dart';

LiveMessage _message({
  required LiveMessageColor color,
  List<LiveMessageEmoticon>? emoticons,
}) {
  return LiveMessage(
    type: LiveMessageType.chat,
    userName: '用户',
    message: '彩色弹幕',
    color: color,
    emoticons: emoticons,
  );
}

void main() {
  group('buildDanmakuContentItem', () {
    test('开启后将普通彩色文字格式化为不透明白色', () {
      final item = buildDanmakuContentItem(
        _message(color: LiveMessageColor(255, 0, 0)),
        formatColor: true,
      );

      expect(item.text, '彩色弹幕');
      expect(item.color, const Color(0xFFFFFFFF));
    });

    test('关闭后保留平台原始颜色', () {
      final item = buildDanmakuContentItem(
        _message(color: LiveMessageColor(18, 52, 86)),
        formatColor: false,
      );

      expect(item.color, const Color(0xFF123456));
    });

    test('白色弹幕在开启和关闭时都保持白色', () {
      final message = _message(color: LiveMessageColor.white);

      expect(
        buildDanmakuContentItem(message, formatColor: true).color,
        const Color(0xFFFFFFFF),
      );
      expect(
        buildDanmakuContentItem(message, formatColor: false).color,
        const Color(0xFFFFFFFF),
      );
    });

    test('合并文案只覆盖展示文本，不改变颜色和表情载荷', () {
      const emoticons = [
        LiveMessageEmoticon(
          name: '[doge]',
          url: 'https://example.com/doge.png',
          width: 20,
          height: 20,
          large: true,
        ),
      ];
      final message = _message(
        color: LiveMessageColor(255, 0, 0),
        emoticons: emoticons,
      );

      final item = buildDanmakuContentItem(
        message,
        formatColor: true,
        text: '彩色弹幕 ×3',
      );

      expect(item.text, '彩色弹幕 ×3');
      expect(item.color, const Color(0xFFFFFFFF));
      expect(item.extra, same(emoticons));
      expect(message.message, '彩色弹幕');
      expect(message.color.r, 255);
      expect(message.color.g, 0);
      expect(message.color.b, 0);
    });
  });
}
