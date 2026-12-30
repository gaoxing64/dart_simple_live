import 'dart:async';
import 'dart:collection';

import 'package:dio/dio.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/services/translation/chat_translation_models.dart';
import 'package:simple_live_app/services/translation/index_translate_client.dart';

/// 聊天区翻译全局调度服务。
///
/// 负责 LRU 缓存（按模型 + 目标语言 + 原文分域）、在途请求合并、双优先级队列
/// （手动优先、自动满额丢旧保新）、并发上限控制及 429 / 连续失败指数退避。
class ChatTranslationService extends GetxService {
  ChatTranslationService({
    IndexTranslateClient? client,
    this.maxConcurrent = 3,
    this.maxCacheEntries = 512,
    this.maxPendingAuto = 12,
    DateTime Function()? clock,
  })  : _client = client ?? IndexTranslateClient(),
        _clock = clock ?? DateTime.now;

  static ChatTranslationService get instance => Get.find<ChatTranslationService>();

  final IndexTranslateClient _client;
  final int maxConcurrent;
  final int maxCacheEntries;
  final int maxPendingAuto;
  final DateTime Function() _clock;

  final LinkedHashMap<String, String> _cache = LinkedHashMap();
  final Map<String, Future<ChatTranslationResult>> _inFlight = {};
  final Queue<_TranslationJob> _manualQueue = Queue();
  final Queue<_TranslationJob> _autoQueue = Queue();

  int _activeCount = 0;
  DateTime? _autoBackoffUntil;
  int _consecutiveAutoErrors = 0;
  int _rateLimitStreak = 0;
  Timer? _backoffClearTimer;
  bool _closed = false;

  /// 当前自动翻译是否处于限流 / 连续错误退避冷却中。
  final RxBool autoBackoffActive = false.obs;

  static final RegExp _whitespacePattern = RegExp(r'\s+');

  String _normalizeText(String text) => text.replaceAll(_whitespacePattern, ' ').trim();

  String _cacheKey({
    required String text,
    required String targetLang,
    required String model,
  }) {
    final normalizedModel = IndexTranslateModel.normalize(model);
    final normalizedLang = ChatTranslationLanguage.normalize(targetLang);
    final normalizedText = _normalizeText(text);
    return '$normalizedModel|$normalizedLang|$normalizedText';
  }

  /// 查询缓存；命中时刷新 LRU 顺序。
  String? lookupCache({
    required String text,
    required String targetLang,
    required String model,
  }) {
    final key = _cacheKey(text: text, targetLang: targetLang, model: model);
    final cached = _cache.remove(key);
    if (cached == null) {
      return null;
    }
    _cache[key] = cached;
    return cached;
  }

  void _putCache(String key, String value) {
    _cache.remove(key);
    _cache[key] = value;
    while (_cache.length > maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
  }

  bool _isAutoBackoffActive() {
    final until = _autoBackoffUntil;
    if (until == null) {
      return false;
    }
    if (_clock().isBefore(until)) {
      return true;
    }
    _clearAutoBackoff();
    return false;
  }

  void _enterAutoBackoff(Duration duration) {
    final until = _clock().add(duration);
    if (_autoBackoffUntil == null || until.isAfter(_autoBackoffUntil!)) {
      _autoBackoffUntil = until;
    }
    autoBackoffActive.value = true;
    _backoffClearTimer?.cancel();
    _backoffClearTimer = Timer(duration, () {
      if (!_closed && !_isAutoBackoffActive()) {
        autoBackoffActive.value = false;
        _drainQueue();
      }
    });
  }

  void _clearAutoBackoff() {
    _autoBackoffUntil = null;
    _backoffClearTimer?.cancel();
    _backoffClearTimer = null;
    autoBackoffActive.value = false;
  }

  /// 发起一条翻译请求（自动走 LRU 缓存与在途合并）。
  Future<ChatTranslationResult> translate({
    required String text,
    required String targetLang,
    required String model,
    bool manual = false,
    bool Function()? isStillRelevant,
    CancelToken? cancelToken,
  }) {
    if (_closed) {
      return Future.value(const ChatTranslationResult(ok: false, cancelled: true));
    }

    final normalizedText = _normalizeText(text);
    if (normalizedText.isEmpty) {
      return Future.value(
        const ChatTranslationResult(ok: false, errorMessage: '无可翻译文本'),
      );
    }

    final normalizedModel = IndexTranslateModel.normalize(model);
    final normalizedLang = ChatTranslationLanguage.normalize(targetLang);
    final key = '$normalizedModel|$normalizedLang|$normalizedText';

    final cached = lookupCache(
      text: normalizedText,
      targetLang: normalizedLang,
      model: normalizedModel,
    );
    if (cached != null) {
      return Future.value(
        ChatTranslationResult(
          ok: true,
          translatedText: cached,
          fromCache: true,
        ),
      );
    }

    final existing = _inFlight[key];
    if (existing != null) {
      return existing;
    }

    if (!manual && _isAutoBackoffActive()) {
      return Future.value(
        const ChatTranslationResult(
          ok: false,
          rateLimited: true,
          errorMessage: '翻译冷却中',
        ),
      );
    }

    final job = _TranslationJob(
      key: key,
      text: normalizedText,
      targetLang: normalizedLang,
      model: normalizedModel,
      manual: manual,
      isStillRelevant: isStillRelevant,
      cancelToken: cancelToken,
    );

    if (manual) {
      _manualQueue.addLast(job);
    } else {
      while (_autoQueue.length >= maxPendingAuto) {
        final evicted = _autoQueue.removeFirst();
        _cancelJob(evicted);
      }
      _autoQueue.addLast(job);
    }

    final future = job.completer.future;
    _inFlight[key] = future;
    future.whenComplete(() {
      if (identical(_inFlight[key], future)) {
        _inFlight.remove(key);
      }
    });

    _drainQueue();
    return future;
  }

  void _cancelJob(_TranslationJob job) {
    final future = job.completer.future;
    if (identical(_inFlight[job.key], future)) {
      _inFlight.remove(job.key);
    }
    if (!job.completer.isCompleted) {
      job.completer.complete(
        const ChatTranslationResult(ok: false, cancelled: true),
      );
    }
  }

  _TranslationJob? _pickNextJob() {
    if (_manualQueue.isNotEmpty) {
      return _manualQueue.removeFirst();
    }
    if (_autoQueue.isNotEmpty && !_isAutoBackoffActive()) {
      return _autoQueue.removeFirst();
    }
    return null;
  }

  void _drainQueue() {
    while (!_closed && _activeCount < maxConcurrent) {
      final job = _pickNextJob();
      if (job == null) {
        break;
      }
      if ((job.cancelToken?.isCancelled ?? false) || (job.isStillRelevant != null && !job.isStillRelevant!())) {
        _cancelJob(job);
        continue;
      }
      _activeCount++;
      unawaited(_runJob(job));
    }
  }

  Future<void> _runJob(_TranslationJob job) async {
    ChatTranslationResult result;
    try {
      result = await _client.translate(
        text: job.text,
        targetLang: job.targetLang,
        model: job.model,
        cancelToken: job.cancelToken,
      );
    } catch (_) {
      result = const ChatTranslationResult(ok: false, errorMessage: '翻译请求失败');
    }

    if (result.ok && result.translatedText != null) {
      _putCache(job.key, result.translatedText!);
      _consecutiveAutoErrors = 0;
      _rateLimitStreak = 0;
      _clearAutoBackoff();
    } else if (!result.cancelled) {
      if (result.rateLimited) {
        _rateLimitStreak++;
        final computed = (5 * (1 << (_rateLimitStreak - 1).clamp(0, 3))).clamp(5, 30);
        final seconds = result.retryAfterSeconds?.clamp(5, 60) ?? computed;
        _enterAutoBackoff(Duration(seconds: seconds));
      } else {
        _consecutiveAutoErrors++;
        if (_consecutiveAutoErrors >= 3) {
          final seconds = switch (_consecutiveAutoErrors) {
            3 => 5,
            4 => 15,
            _ => 30,
          };
          _enterAutoBackoff(Duration(seconds: seconds));
        }
      }
    }

    if (!job.completer.isCompleted) {
      job.completer.complete(result);
    }
    _activeCount--;
    _drainQueue();
  }

  @override
  void onClose() {
    _closed = true;
    _clearAutoBackoff();
    while (_manualQueue.isNotEmpty) {
      _cancelJob(_manualQueue.removeFirst());
    }
    while (_autoQueue.isNotEmpty) {
      _cancelJob(_autoQueue.removeFirst());
    }
    _inFlight.clear();
    _client.close();
    super.onClose();
  }
}

class _TranslationJob {
  _TranslationJob({
    required this.key,
    required this.text,
    required this.targetLang,
    required this.model,
    required this.manual,
    this.isStillRelevant,
    this.cancelToken,
  });

  final String key;
  final String text;
  final String targetLang;
  final String model;
  final bool manual;
  final bool Function()? isStillRelevant;
  final CancelToken? cancelToken;
  final Completer<ChatTranslationResult> completer = Completer();
}
