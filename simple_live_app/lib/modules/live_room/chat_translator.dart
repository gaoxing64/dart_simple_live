import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/services/translation/chat_translation_filter.dart';
import 'package:simple_live_app/services/translation/chat_translation_models.dart';
import 'package:simple_live_app/services/translation/chat_translation_service.dart';

/// 单个直播间内的聊天区翻译协调器。
///
/// 以 [LiveMessage] 对象身份为键保存翻译状态（不改动 `livecore`），
/// 随消息窗口裁剪、换台（[reset]）与退出房间（[dispose]）自动回收。
class RoomChatTranslator {
  RoomChatTranslator({
    required Site Function() siteProvider,
    required bool Function() isFocusedProvider,
    required bool Function(LiveMessage) isMessageAlive,
    required VoidCallback onTranslationExpanded,
    ChatTranslationService? service,
    AppSettingsController Function()? settingsProvider,
  })  : _siteProvider = siteProvider,
        _isFocusedProvider = isFocusedProvider,
        _isMessageAlive = isMessageAlive,
        _onTranslationExpanded = onTranslationExpanded,
        _injectedService = service,
        _settingsProvider = settingsProvider ?? (() => AppSettingsController.instance);

  /// 聊天区手动从关切到开时，顺带补翻最近多少条未译消息以提供即时反馈。
  static const int kToggleBackfillCount = 6;

  final Site Function() _siteProvider;
  final bool Function() _isFocusedProvider;
  final bool Function(LiveMessage) _isMessageAlive;
  final VoidCallback _onTranslationExpanded;
  final ChatTranslationService? _injectedService;
  final AppSettingsController Function() _settingsProvider;

  /// 当前房间会话级临时覆盖：`null` 跟随全局设置与海外平台策略。
  final RxnBool roomOverride = RxnBool();

  final Map<LiveMessage, Rxn<ChatTranslationEntry>> _entries = {};

  int _roomGeneration = 0;
  int _autoGeneration = 0;
  CancelToken _roomCancelToken = CancelToken();
  CancelToken _autoCancelToken = CancelToken();

  ChatTranslationService? get _service {
    if (_injectedService != null) {
      return _injectedService;
    }
    return Get.isRegistered<ChatTranslationService>() ? ChatTranslationService.instance : null;
  }

  /// 当前房间自动翻译是否生效（读取 Rx 字段，可在 `Obx` 中直接订阅）。
  bool get isAutoTranslateActive {
    final override = roomOverride.value;
    if (override != null) {
      return override;
    }
    final settings = _settingsProvider();
    final enabled = settings.chatTranslateEnabled.value;
    final scope = ChatTranslateScope.fromStorage(settings.chatTranslateScope.value);
    if (!enabled) {
      return false;
    }
    return scope == ChatTranslateScope.allSites || _siteProvider().isOverseas;
  }

  /// 获取某条消息的响应式翻译槽位（供气泡单独订阅，实现精细化局部重建）。
  Rxn<ChatTranslationEntry> entryOf(LiveMessage message) =>
      _entries.putIfAbsent(message, () => Rxn<ChatTranslationEntry>());

  /// 读取某条消息当前的翻译条目（不创建新槽位）。
  ChatTranslationEntry? peekEntry(LiveMessage message) => _entries[message]?.value;

  /// 一键切换当前房间的自动翻译状态。
  ///
  /// 开启时会顺带补翻最近 [kToggleBackfillCount] 条未译消息；关闭时取消排队中的自动任务。
  bool toggleAutoTranslate({Iterable<LiveMessage> recentMessages = const []}) {
    final next = !isAutoTranslateActive;
    roomOverride.value = next;
    if (next) {
      final candidates = recentMessages.where((m) => m.userName != 'LiveSysMessage').toList(growable: false);
      final start = candidates.length > kToggleBackfillCount ? candidates.length - kToggleBackfillCount : 0;
      for (var i = start; i < candidates.length; i++) {
        _enqueueAuto(candidates[i]);
      }
    } else {
      _cancelPendingAuto();
    }
    return next;
  }

  /// 处理刚进入聊天列表的新消息（仅在自动翻译开启且本房间为聚焦格时生效）。
  void onNewMessages(Iterable<LiveMessage> added) {
    if (!isAutoTranslateActive || !_isFocusedProvider()) {
      return;
    }
    for (final msg in added) {
      if (msg.userName == 'LiveSysMessage') {
        continue;
      }
      _enqueueAuto(msg);
    }
  }

  void _enqueueAuto(LiveMessage msg) {
    final service = _service;
    if (service == null) {
      return;
    }
    final text = extractTranslatableText(msg);
    final settings = _settingsProvider();
    final targetLang = ChatTranslationLanguage.normalize(settings.chatTranslateTargetLang.value);
    final model = IndexTranslateModel.normalize(settings.chatTranslateModel.value);
    if (shouldSkipAutoTranslate(text, targetLang: targetLang)) {
      return;
    }
    final existing = peekEntry(msg);
    if (existing != null &&
        existing.targetLang == targetLang &&
        existing.model == model &&
        (existing.status == ChatTranslationStatus.translated || existing.status == ChatTranslationStatus.translating)) {
      return;
    }

    final roomGen = _roomGeneration;
    final autoGen = _autoGeneration;
    unawaited(
      service
          .translate(
        text: text,
        targetLang: targetLang,
        model: model,
        manual: false,
        cancelToken: _autoCancelToken,
        isStillRelevant: () => roomGen == _roomGeneration && autoGen == _autoGeneration && _isMessageAlive(msg),
      )
          .then((result) {
        if (roomGen != _roomGeneration || autoGen != _autoGeneration || !_isMessageAlive(msg)) {
          return;
        }
        if (peekEntry(msg)?.manual == true) {
          return;
        }
        if (result.ok && isMeaningfulTranslation(text, result.translatedText)) {
          entryOf(msg).value = ChatTranslationEntry(
            status: ChatTranslationStatus.translated,
            targetLang: targetLang,
            model: model,
            translatedText: result.translatedText!.trim(),
            manual: false,
          );
          _onTranslationExpanded();
        }
      }),
    );
  }

  /// 手动翻译单条消息（跳过目标语言启发式过滤，高优先级，失败时展示重试态）。
  Future<void> translateManually(LiveMessage msg) async {
    if (msg.userName == 'LiveSysMessage') {
      return;
    }
    final text = extractTranslatableText(msg);
    if (text.isEmpty) {
      return;
    }
    final service = _service;
    if (service == null) {
      return;
    }
    final settings = _settingsProvider();
    final targetLang = ChatTranslationLanguage.normalize(settings.chatTranslateTargetLang.value);
    final model = IndexTranslateModel.normalize(settings.chatTranslateModel.value);
    final roomGen = _roomGeneration;

    entryOf(msg).value = ChatTranslationEntry(
      status: ChatTranslationStatus.translating,
      targetLang: targetLang,
      model: model,
      manual: true,
    );

    final result = await service.translate(
      text: text,
      targetLang: targetLang,
      model: model,
      manual: true,
      cancelToken: _roomCancelToken,
      isStillRelevant: () => roomGen == _roomGeneration && _isMessageAlive(msg),
    );

    if (roomGen != _roomGeneration || !_isMessageAlive(msg)) {
      return;
    }

    if (result.cancelled) {
      final current = peekEntry(msg);
      if (current != null && current.status == ChatTranslationStatus.translating) {
        entryOf(msg).value = null;
      }
      return;
    }

    final translated = result.translatedText?.trim();
    if (result.ok && translated != null && translated.isNotEmpty) {
      entryOf(msg).value = ChatTranslationEntry(
        status: ChatTranslationStatus.translated,
        targetLang: targetLang,
        model: model,
        translatedText: translated,
        manual: true,
      );
      _onTranslationExpanded();
    } else {
      entryOf(msg).value = ChatTranslationEntry(
        status: ChatTranslationStatus.failed,
        targetLang: targetLang,
        model: model,
        errorMessage: result.errorMessage ?? '翻译失败',
        manual: true,
      );
    }
  }

  /// 隐藏/清除单条消息的译文。
  void hideTranslation(LiveMessage msg) {
    final slot = _entries[msg];
    if (slot != null) {
      slot.value = null;
    }
  }

  /// 目标语言或模型变更时清理不再匹配的旧译文，并取消待发的自动任务。
  void invalidateForConfigChange() {
    _cancelPendingAuto();
    final settings = _settingsProvider();
    final targetLang = ChatTranslationLanguage.normalize(settings.chatTranslateTargetLang.value);
    final model = IndexTranslateModel.normalize(settings.chatTranslateModel.value);
    for (final slot in _entries.values) {
      final value = slot.value;
      if (value != null && (value.targetLang != targetLang || value.model != model)) {
        slot.value = null;
      }
    }
  }

  /// 清理已滑出消息上限的条目，避免长期观看内存累积。
  void prune(Iterable<LiveMessage> aliveMessages) {
    if (_entries.isEmpty) {
      return;
    }
    final alive = aliveMessages.toSet();
    _entries.removeWhere((msg, _) => !alive.contains(msg));
  }

  void _cancelPendingAuto() {
    _autoGeneration++;
    _autoCancelToken.cancel();
    _autoCancelToken = CancelToken();
  }

  /// 换台时复位：取消在途请求、清掉条目与会话级覆盖。
  void reset() {
    _roomGeneration++;
    _autoGeneration++;
    _roomCancelToken.cancel();
    _autoCancelToken.cancel();
    _roomCancelToken = CancelToken();
    _autoCancelToken = CancelToken();
    roomOverride.value = null;
    _entries.clear();
  }

  /// 退出房间时回收所有在途请求与条目。
  void dispose() {
    _roomGeneration++;
    _autoGeneration++;
    _roomCancelToken.cancel();
    _autoCancelToken.cancel();
    _entries.clear();
  }
}
