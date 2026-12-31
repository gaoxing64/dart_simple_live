import 'package:livecore/livecore.dart';
import 'package:simple_live_app/modules/live_room/player/danmaku_emoticon.dart';

final RegExp _whitespacePattern = RegExp(r'\s+');
final RegExp _urlPattern = RegExp(r'(?:https?://|www\.)\S+', caseSensitive: false);
final RegExp _mentionPattern = RegExp(r'@[\w.-]+');

String _collapseWhitespace(String input) => input.replaceAll(_whitespacePattern, ' ').trim();

/// 提取消息中可用于翻译的纯文本（剥离表情占位符并折叠多余空白）。
String extractTranslatableText(LiveMessage message) {
  final emoticons = message.emoticons;
  if (emoticons == null || emoticons.isEmpty) {
    return _collapseWhitespace(message.message);
  }
  final segments = splitDanmakuSegments(message.message, emoticons);
  final buffer = StringBuffer();
  for (final segment in segments) {
    if (segment is DanmakuTextSegment) {
      if (buffer.isNotEmpty) {
        buffer.write(' ');
      }
      buffer.write(segment.text);
    }
  }
  return _collapseWhitespace(buffer.toString());
}

class _ScriptCounts {
  int han = 0;
  int hiragana = 0;
  int katakana = 0;
  int hangul = 0;
  int asciiLatin = 0;
  int cyrillic = 0;
  int otherLetters = 0;

  int get total => han + hiragana + katakana + hangul + asciiLatin + cyrillic + otherLetters;
}

_ScriptCounts _countScripts(String text) {
  final counts = _ScriptCounts();
  for (final rune in text.runes) {
    if ((rune >= 0x4E00 && rune <= 0x9FFF) ||
        (rune >= 0x3400 && rune <= 0x4DBF) ||
        (rune >= 0xF900 && rune <= 0xFAFF)) {
      counts.han++;
    } else if (rune >= 0x3040 && rune <= 0x309F) {
      counts.hiragana++;
    } else if ((rune >= 0x30A0 && rune <= 0x30FF) ||
        (rune >= 0x31F0 && rune <= 0x31FF) ||
        (rune >= 0xFF66 && rune <= 0xFF9D)) {
      counts.katakana++;
    } else if ((rune >= 0xAC00 && rune <= 0xD7AF) ||
        (rune >= 0x1100 && rune <= 0x11FF) ||
        (rune >= 0x3130 && rune <= 0x318F)) {
      counts.hangul++;
    } else if ((rune >= 0x41 && rune <= 0x5A) || (rune >= 0x61 && rune <= 0x7A)) {
      counts.asciiLatin++;
    } else if (rune >= 0x0400 && rune <= 0x04FF) {
      counts.cyrillic++;
    } else if ((rune >= 0x00C0 && rune <= 0x024F) ||
        (rune >= 0x0370 && rune <= 0x03FF) ||
        (rune >= 0x0590 && rune <= 0x05FF) ||
        (rune >= 0x0600 && rune <= 0x06FF) ||
        (rune >= 0x0900 && rune <= 0x097F) ||
        (rune >= 0x0E00 && rune <= 0x0E7F)) {
      counts.otherLetters++;
    }
  }
  return counts;
}

bool _isRepeatedSingleChar(String text) {
  final compact = text.replaceAll(_whitespacePattern, '').toLowerCase();
  final runes = compact.runes.toList(growable: false);
  if (runes.length < 3) {
    return false;
  }
  final first = runes.first;
  return runes.every((r) => r == first);
}

bool _isAlreadyTargetLanguage(_ScriptCounts counts, String targetLang) {
  final total = counts.total;
  if (total == 0) {
    return false;
  }
  switch (targetLang) {
    case 'zh':
      // 含假名或谚文时不得判定为中文，避免误跳过含汉字的日语（如「今日の配信最高」）。
      return counts.han > 0 &&
          counts.hiragana == 0 &&
          counts.katakana == 0 &&
          counts.hangul == 0 &&
          (counts.han / total) >= 0.5;
    case 'en':
      return counts.asciiLatin > 0 &&
          counts.han == 0 &&
          counts.hiragana == 0 &&
          counts.katakana == 0 &&
          counts.hangul == 0 &&
          counts.cyrillic == 0 &&
          counts.otherLetters == 0 &&
          (counts.asciiLatin / total) >= 0.8;
    case 'ja':
      return (counts.hiragana + counts.katakana) > 0 &&
          ((counts.hiragana + counts.katakana + counts.han) / total) >= 0.6;
    case 'ko':
      return counts.hangul > 0 && (counts.hangul / total) >= 0.5;
    case 'ru':
      return counts.cyrillic > 0 && (counts.cyrillic / total) >= 0.6;
    default:
      // 法语/德语/西班牙语同属拉丁字母体系，不做激进跳过以免漏翻英文消息。
      return false;
  }
}

/// 判断文本在自动翻译模式下是否应该跳过。
bool shouldSkipAutoTranslate(String text, {required String targetLang}) {
  final normalized = _collapseWhitespace(text);
  if (normalized.isEmpty) {
    return true;
  }
  if (normalized.startsWith('!')) {
    return true;
  }
  final stripped = _collapseWhitespace(
    normalized.replaceAll(_urlPattern, ' ').replaceAll(_mentionPattern, ' '),
  );
  if (stripped.isEmpty) {
    return true;
  }
  if (_isRepeatedSingleChar(stripped)) {
    return true;
  }
  final counts = _countScripts(stripped);
  if (counts.total == 0) {
    return true;
  }
  if (counts.asciiLatin == 1 && counts.total == 1) {
    return true;
  }
  return _isAlreadyTargetLanguage(counts, targetLang);
}

/// 判断译文是否与原文有实质差异（避免双语对照模式下重复显示两行相同内容）。
bool isMeaningfulTranslation(String source, String? translated) {
  if (translated == null) {
    return false;
  }
  final normalizedSource = _collapseWhitespace(source).toLowerCase();
  final normalizedTranslated = _collapseWhitespace(translated).toLowerCase();
  return normalizedTranslated.isNotEmpty && normalizedTranslated != normalizedSource;
}
