import 'package:flutter_test/flutter_test.dart';
import 'package:livecore/livecore.dart';
import 'package:simple_live_app/services/translation/chat_translation_filter.dart';

LiveMessage _msg(String text, {List<LiveMessageEmoticon>? emoticons}) {
  return LiveMessage(
    type: LiveMessageType.chat,
    userName: 'tester',
    message: text,
    color: LiveMessageColor.white,
    emoticons: emoticons,
  );
}

void main() {
  group('extractTranslatableText', () {
    test('strips emoticons and collapses whitespace', () {
      const doge = LiveMessageEmoticon(
        name: '[doge]',
        url: 'https://example.com/doge.png',
      );
      expect(extractTranslatableText(_msg('[doge]')), '[doge]');
      expect(extractTranslatableText(_msg('  hello   [doge]  world ')), 'hello [doge] world');
      expect(extractTranslatableText(_msg('hello [doge]', emoticons: const [doge])), 'hello');
      expect(extractTranslatableText(_msg('[doge]', emoticons: const [doge])), isEmpty);
    });
  });

  group('shouldSkipAutoTranslate', () {
    test('skips commands, URLs, mentions, symbols, single chars, and spam', () {
      for (final noise in [
        '',
        '   ',
        '!drops',
        '!uptime',
        'https://example.com/stream',
        'www.twitch.tv/test',
        '@streamer',
        '12345',
        '😂😂😂',
        '!!!???',
        'W',
        'L',
        'F',
        'wwwwww',
        'kkkkk',
        '23333',
      ]) {
        expect(
          shouldSkipAutoTranslate(noise, targetLang: 'zh'),
          isTrue,
          reason: 'expected "$noise" to be skipped',
        );
      }
    });

    test('zh target skips Chinese but does not skip Japanese Kanji+Kana, Korean, or English', () {
      expect(shouldSkipAutoTranslate('主播太强了', targetLang: 'zh'), isTrue);
      expect(shouldSkipAutoTranslate('今日の配信最高', targetLang: 'zh'), isFalse);
      expect(shouldSkipAutoTranslate('こんにちは', targetLang: 'zh'), isFalse);
      expect(shouldSkipAutoTranslate('안녕하세요 여러분', targetLang: 'zh'), isFalse);
      expect(shouldSkipAutoTranslate("let's go!", targetLang: 'zh'), isFalse);
    });

    test('en target skips English but keeps CJK text', () {
      expect(shouldSkipAutoTranslate('nice play bro', targetLang: 'en'), isTrue);
      expect(shouldSkipAutoTranslate('你好', targetLang: 'en'), isFalse);
      expect(shouldSkipAutoTranslate('こんにちは', targetLang: 'en'), isFalse);
    });

    test('isMeaningfulTranslation rejects empty and identical normalized text', () {
      expect(isMeaningfulTranslation('Hello', null), isFalse);
      expect(isMeaningfulTranslation('Hello', '   '), isFalse);
      expect(isMeaningfulTranslation('Hello   world', 'hello world'), isFalse);
      expect(isMeaningfulTranslation('Hello world', '你好世界'), isTrue);
    });
  });
}
