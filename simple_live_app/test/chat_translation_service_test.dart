import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/services/translation/chat_translation_models.dart';
import 'package:simple_live_app/services/translation/chat_translation_service.dart';
import 'package:simple_live_app/services/translation/index_translate_client.dart';

class _FakeClient extends IndexTranslateClient {
  _FakeClient(this.handler);

  final Future<ChatTranslationResult> Function(String text, String targetLang, String model) handler;

  int callCount = 0;
  int activeCount = 0;
  int maxObservedActive = 0;
  final List<String> dispatchedTexts = [];

  @override
  Future<ChatTranslationResult> translate({
    required String text,
    required String targetLang,
    required String model,
    CancelToken? cancelToken,
  }) async {
    callCount++;
    activeCount++;
    if (activeCount > maxObservedActive) {
      maxObservedActive = activeCount;
    }
    dispatchedTexts.add(text);
    try {
      return await handler(text, targetLang, model);
    } finally {
      activeCount--;
    }
  }
}

void main() {
  test('caches per model and targetLang and deduplicates in-flight calls', () async {
    final gate = Completer<ChatTranslationResult>();
    final client = _FakeClient((text, targetLang, model) => gate.future);
    final service = ChatTranslationService(client: client);
    addTearDown(service.onClose);

    final f1 = service.translate(text: 'hello', targetLang: 'zh', model: 'Index-Translate-2B');
    final f2 = service.translate(text: 'hello', targetLang: 'zh', model: 'Index-Translate-2B');
    final f3 = service.translate(text: 'hello', targetLang: 'zh', model: 'Index-Translate-2B');
    expect(client.callCount, 1);

    gate.complete(const ChatTranslationResult(ok: true, translatedText: '你好'));
    final results = await Future.wait([f1, f2, f3]);
    expect(results.every((r) => r.ok && r.translatedText == '你好'), isTrue);

    final cached = await service.translate(text: 'hello', targetLang: 'zh', model: 'Index-Translate-2B');
    expect(cached.fromCache, isTrue);
    expect(client.callCount, 1);

    final otherModel = Completer<ChatTranslationResult>()
      ..complete(const ChatTranslationResult(ok: true, translatedText: '您好'));
    final client2 = _FakeClient((_, __, ___) => otherModel.future);
    final service2 = ChatTranslationService(client: client2);
    addTearDown(service2.onClose);
    await service2.translate(text: 'hello', targetLang: 'zh', model: 'Index-Translate-2B');
    await service2.translate(text: 'hello', targetLang: 'zh', model: 'Index-Translate-9B');
    await service2.translate(text: 'hello', targetLang: 'ja', model: 'Index-Translate-2B');
    expect(client2.callCount, 3);
  });

  test('enforces maxConcurrent, evicts oldest auto jobs, and prioritizes manual jobs', () async {
    final gates = <String, Completer<ChatTranslationResult>>{};
    final client = _FakeClient((text, targetLang, model) {
      final completer = Completer<ChatTranslationResult>();
      gates[text] = completer;
      return completer.future;
    });

    final service = ChatTranslationService(
      client: client,
      maxConcurrent: 3,
      maxPendingAuto: 2,
    );
    addTearDown(service.onClose);

    // 3 running + 2 pending auto -> enqueueing auto-6 evicts auto-4.
    final futures = <String, Future<ChatTranslationResult>>{};
    for (var i = 1; i <= 6; i++) {
      final label = 'auto-$i';
      futures[label] = service.translate(
        text: label,
        targetLang: 'zh',
        model: 'Index-Translate-2B',
        manual: false,
      );
    }
    expect(client.maxObservedActive, 3);
    expect(await futures['auto-4']!, isA<ChatTranslationResult>().having((r) => r.cancelled, 'cancelled', isTrue));

    // Manual job jumps ahead of remaining auto queue.
    final manualFuture = service.translate(
      text: 'manual-1',
      targetLang: 'zh',
      model: 'Index-Translate-2B',
      manual: true,
    );

    gates['auto-1']!.complete(const ChatTranslationResult(ok: true, translatedText: '译1'));
    await Future<void>.delayed(Duration.zero);
    expect(client.dispatchedTexts[3], 'manual-1');

    for (final entry in gates.entries) {
      if (!entry.value.isCompleted) {
        entry.value.complete(ChatTranslationResult(ok: true, translatedText: '译-${entry.key}'));
      }
    }
    final manualResult = await manualFuture;
    expect(manualResult.ok, isTrue);
    expect(client.dispatchedTexts, containsAll(['auto-5', 'auto-6', 'manual-1']));
  });

  test('skips irrelevant queued jobs without dispatching HTTP request', () async {
    final gate = Completer<ChatTranslationResult>();
    final client = _FakeClient((text, _, __) =>
        text == 'first' ? gate.future : Future.value(const ChatTranslationResult(ok: true, translatedText: 'ok')));
    final service = ChatTranslationService(client: client, maxConcurrent: 1);
    addTearDown(service.onClose);

    final f1 = service.translate(text: 'first', targetLang: 'zh', model: 'Index-Translate-2B');
    var relevant = true;
    final f2 = service.translate(
      text: 'second',
      targetLang: 'zh',
      model: 'Index-Translate-2B',
      isStillRelevant: () => relevant,
    );
    relevant = false;
    gate.complete(const ChatTranslationResult(ok: true, translatedText: '一'));

    expect((await f1).ok, isTrue);
    expect((await f2).cancelled, isTrue);
    expect(client.dispatchedTexts, ['first']);
  });

  test('429 triggers auto backoff while manual still runs and clears backoff on success', () async {
    var now = DateTime(2026, 1, 1, 12, 0, 0);
    var return429 = true;
    final client = _FakeClient((text, _, __) async {
      if (return429) {
        return const ChatTranslationResult(
          ok: false,
          rateLimited: true,
          retryAfterSeconds: 10,
          errorMessage: 'rate limited',
        );
      }
      return ChatTranslationResult(ok: true, translatedText: '译:$text');
    });
    final service = ChatTranslationService(
      client: client,
      clock: () => now,
    );
    addTearDown(service.onClose);

    final first = await service.translate(text: 'a', targetLang: 'zh', model: 'Index-Translate-2B');
    expect(first.rateLimited, isTrue);
    expect(service.autoBackoffActive.value, isTrue);

    final skippedAuto = await service.translate(text: 'b', targetLang: 'zh', model: 'Index-Translate-2B');
    expect(skippedAuto.rateLimited, isTrue);
    expect(client.callCount, 1);

    // Manual call bypasses auto backoff and clears it on success.
    return429 = false;
    final manual = await service.translate(text: 'c', targetLang: 'zh', model: 'Index-Translate-2B', manual: true);
    expect(manual.ok, isTrue);
    expect(service.autoBackoffActive.value, isFalse);

    final autoAfter = await service.translate(text: 'd', targetLang: 'zh', model: 'Index-Translate-2B');
    expect(autoAfter.ok, isTrue);
  });
}
