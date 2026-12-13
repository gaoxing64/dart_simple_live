import 'dart:ui';

import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:livecore/livecore.dart';

DanmakuContentItem<dynamic> buildDanmakuContentItem(
  LiveMessage message, {
  required bool formatColor,
  String? text,
}) {
  return DanmakuContentItem<dynamic>(
    text ?? message.message,
    color:
        formatColor ? const Color(0xFFFFFFFF) : Color.fromARGB(255, message.color.r, message.color.g, message.color.b),
    extra: message.emoticons,
  );
}
