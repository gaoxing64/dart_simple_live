import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/services/translation/chat_translation_models.dart';
import 'package:simple_live_app/services/translation/index_translate_client.dart';

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return handler(options);
  }
}

void main() {
  group('IndexTranslateClient protocol helpers', () {
    test('buildPrompt aligns with official call_api.py format', () {
      expect(
        IndexTranslateClient.buildPrompt(text: 'Hello, world!', targetLang: 'zh'),
        '请将以下文本翻译为中文，直接输出翻译结果，不要进行任何解释。\n\nHello, world!',
      );
      expect(
        IndexTranslateClient.buildPrompt(text: '你好', targetLang: 'en'),
        '请将以下文本翻译为英语，直接输出翻译结果，不要进行任何解释。\n\n你好',
      );
      expect(
        IndexTranslateClient.buildPrompt(text: 'hello', targetLang: 'ja'),
        '请将以下文本翻译为日语，直接输出翻译结果，不要进行任何解释。\n\nhello',
      );
      expect(
        IndexTranslateClient.buildPrompt(text: 'hello', targetLang: 'ko'),
        '请将以下文本翻译为韩语，直接输出翻译结果，不要进行任何解释。\n\nhello',
      );
    });

    test('buildRequestBody disables thinking and normalizes unknown model', () {
      final body = IndexTranslateClient.buildRequestBody(
        text: '  hello  ',
        targetLang: 'zh',
        model: 'Index-Translate-9B',
      );
      expect(body['model'], 'Index-Translate-9B');
      expect(body['temperature'], 0.0);
      expect(body['stream'], isFalse);
      expect(body['max_tokens'], 256);
      expect(body['chat_template_kwargs'], {'enable_thinking': false});
      final messages = body['messages'] as List<dynamic>;
      expect(messages, hasLength(1));
      expect((messages.first as Map<String, dynamic>)['role'], 'user');
      expect((messages.first as Map<String, dynamic>)['content'], contains('翻译为中文'));

      final fallback = IndexTranslateClient.buildRequestBody(
        text: 'x',
        targetLang: 'zh',
        model: 'gpt-4o',
      );
      expect(fallback['model'], IndexTranslateModel.kDefaultModel);
    });

    test('stripThink removes CoT blocks and trims whitespace', () {
      expect(IndexTranslateClient.stripThink('<think>推理中</think>\n  你好世界  '), '你好世界');
      expect(IndexTranslateClient.stripThink('<think>  你好 '), '你好');
      expect(IndexTranslateClient.stripThink('  直接译文  '), '直接译文');
    });
  });

  group('IndexTranslateClient HTTP behavior', () {
    test('sends required User-Agent, omits Authorization, and parses 200 response', () async {
      RequestOptions? captured;
      final dio = Dio()
        ..httpClientAdapter = _MockAdapter((options) async {
          captured = options;
          final payload = json.encode({
            'choices': [
              {
                'message': {'content': '<think>x</think> 晚上好'},
              },
            ],
          });
          return ResponseBody.fromString(
            payload,
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

      final client = IndexTranslateClient(dio: dio);
      final result = await client.translate(
        text: 'Good evening',
        targetLang: 'zh',
        model: 'Index-Translate-2B',
      );

      expect(result.ok, isTrue);
      expect(result.translatedText, '晚上好');
      expect(captured, isNotNull);
      expect(captured!.uri.toString(), IndexTranslateClient.kEndpoint);
      expect(captured!.headers['User-Agent'], IndexTranslateClient.kUserAgent);
      expect(captured!.headers.containsKey('Authorization'), isFalse);
      expect(captured!.headers.containsKey('authorization'), isFalse);
    });

    test('parses HTTP 429 and Retry-After header as rate limited', () async {
      final dio = Dio()
        ..httpClientAdapter = _MockAdapter((options) async {
          return ResponseBody.fromString(
            '{"error":"too many requests"}',
            429,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
              'retry-after': ['15'],
            },
          );
        });

      final client = IndexTranslateClient(dio: dio);
      final result = await client.translate(
        text: 'hello',
        targetLang: 'zh',
        model: 'Index-Translate-2B',
      );

      expect(result.ok, isFalse);
      expect(result.rateLimited, isTrue);
      expect(result.retryAfterSeconds, 15);
    });

    test('returns structured cancelled and error results without throwing', () async {
      final dio500 = Dio()
        ..httpClientAdapter = _MockAdapter((options) async {
          return ResponseBody.fromString('server error', 500);
        });
      final errorResult = await IndexTranslateClient(dio: dio500).translate(
        text: 'hello',
        targetLang: 'zh',
        model: 'Index-Translate-2B',
      );
      expect(errorResult.ok, isFalse);
      expect(errorResult.rateLimited, isFalse);
      expect(errorResult.cancelled, isFalse);
      expect(errorResult.errorMessage, contains('500'));

      final token = CancelToken()..cancel();
      final cancelResult = await IndexTranslateClient(dio: dio500).translate(
        text: 'hello',
        targetLang: 'zh',
        model: 'Index-Translate-2B',
        cancelToken: token,
      );
      expect(cancelResult.ok, isFalse);
      expect(cancelResult.cancelled, isTrue);
    });
  });
}
