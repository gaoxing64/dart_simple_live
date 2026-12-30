import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/services/translation/chat_translation_models.dart';

/// 哔哩哔哩 Index-Translate 免费公共接口客户端（OpenAI 兼容 Chat Completions，无需 API Key）。
///
/// 请求参数、提示词与请求头严格对齐官方 `bilibili/Index-Translate/inference/llm/call_api.py`
/// 以及参考实现 `metasequoiaime/msime-windows#1549`。
class IndexTranslateClient {
  IndexTranslateClient({
    Dio? dio,
    this.endpoint = kEndpoint,
  })  : _ownsDio = dio == null,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 5),
                sendTimeout: const Duration(seconds: 5),
                receiveTimeout: const Duration(seconds: 8),
                responseType: ResponseType.json,
              ),
            );

  static const String kEndpoint = 'https://index-translate.bilibili.com/v1/chat/completions';
  static const String kUserAgent = 'Index-Translate-Client/1.0';
  static const int kDefaultMaxTokens = 256;

  final Dio _dio;
  final bool _ownsDio;
  final String endpoint;

  /// 构建与官方 `call_api.py` 一致的纯文本翻译提示词。
  static String buildPrompt({
    required String text,
    required String targetLang,
  }) {
    final targetName = ChatTranslationLanguage.apiName(targetLang);
    return '请将以下文本翻译为$targetName，直接输出翻译结果，不要进行任何解释。\n\n${text.trim()}';
  }

  /// 构建请求体：关闭思维链（`enable_thinking: false`），贪心解码（`temperature: 0.0`）。
  static Map<String, dynamic> buildRequestBody({
    required String text,
    required String targetLang,
    required String model,
    int maxTokens = kDefaultMaxTokens,
  }) {
    return {
      'model': IndexTranslateModel.normalize(model),
      'messages': [
        {
          'role': 'user',
          'content': buildPrompt(text: text, targetLang: targetLang),
        },
      ],
      'temperature': 0.0,
      'max_tokens': maxTokens,
      'stream': false,
      'chat_template_kwargs': {
        'enable_thinking': false,
      },
    };
  }

  /// 剥离模型可能返回的 `<think>...</think>` 思维链内容。
  static String stripThink(String raw) {
    var text = raw;
    if (text.contains('</think>')) {
      text = text.split('</think>').skip(1).join('</think>');
    }
    text = text.trim();
    if (text.startsWith('<think>')) {
      text = text.substring('<think>'.length);
    }
    return text.trim();
  }

  /// 安全提取 OpenAI Chat Completions 响应中的译文文本。
  static String? extractTranslatedContent(dynamic data) {
    dynamic payload = data;
    if (payload is String) {
      try {
        payload = json.decode(payload);
      } catch (_) {
        return null;
      }
    }
    if (payload is! Map) {
      return null;
    }
    final choices = payload['choices'];
    if (choices is! List || choices.isEmpty) {
      return null;
    }
    final first = choices.first;
    if (first is! Map) {
      return null;
    }
    final message = first['message'];
    if (message is! Map) {
      return null;
    }
    final content = message['content'];
    if (content is! String) {
      return null;
    }
    final cleaned = stripThink(content);
    return cleaned.isEmpty ? null : cleaned;
  }

  Future<ChatTranslationResult> translate({
    required String text,
    required String targetLang,
    required String model,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.post<dynamic>(
        endpoint,
        data: buildRequestBody(
          text: text,
          targetLang: targetLang,
          model: model,
        ),
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.json,
          headers: const {
            'Content-Type': 'application/json',
            'User-Agent': kUserAgent,
          },
        ),
      );
      final translated = extractTranslatedContent(response.data);
      if (translated == null) {
        return const ChatTranslationResult(
          ok: false,
          errorMessage: '翻译结果为空',
        );
      }
      return ChatTranslationResult(
        ok: true,
        translatedText: translated,
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        return const ChatTranslationResult(
          ok: false,
          cancelled: true,
        );
      }
      final statusCode = e.response?.statusCode;
      if (statusCode == 429) {
        final retryAfterHeader = e.response?.headers.value('retry-after');
        final retryAfter = retryAfterHeader == null ? null : int.tryParse(retryAfterHeader.trim());
        return ChatTranslationResult(
          ok: false,
          rateLimited: true,
          retryAfterSeconds: retryAfter,
          errorMessage: '翻译请求过于频繁，请稍后重试',
        );
      }
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.receiveTimeout) {
        return const ChatTranslationResult(
          ok: false,
          errorMessage: '翻译请求超时',
        );
      }
      if (e.type == DioExceptionType.badResponse) {
        return ChatTranslationResult(
          ok: false,
          errorMessage: '翻译服务异常 (${statusCode ?? 'unknown'})',
        );
      }
      return const ChatTranslationResult(
        ok: false,
        errorMessage: '翻译请求失败',
      );
    } catch (e) {
      Log.d('IndexTranslateClient unexpected error: $e');
      return const ChatTranslationResult(
        ok: false,
        errorMessage: '翻译请求失败',
      );
    }
  }

  void close({bool force = false}) {
    if (_ownsDio) {
      _dio.close(force: force);
    }
  }
}
