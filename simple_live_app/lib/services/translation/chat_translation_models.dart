/// 聊天区译文展示模式。
enum ChatTranslateDisplayMode {
  /// 原文与译文上下对照显示。
  bilingual(0, '双语对照'),

  /// 仅显示译文，隐藏原文。
  translationOnly(1, '仅显示译文');

  const ChatTranslateDisplayMode(this.storageValue, this.label);

  final int storageValue;
  final String label;

  static const Map<int, String> menuMap = {
    0: '双语对照',
    1: '仅显示译文',
  };

  static ChatTranslateDisplayMode fromStorage(int? value) =>
      value == translationOnly.storageValue ? translationOnly : bilingual;
}

/// 自动翻译生效的平台范围。
enum ChatTranslateScope {
  /// 仅在海外平台（如 Twitch）自动生效。
  overseasOnly(0, '仅海外平台（如 Twitch）'),

  /// 所有平台均自动生效。
  allSites(1, '所有平台');

  const ChatTranslateScope(this.storageValue, this.label);

  final int storageValue;
  final String label;

  static const Map<int, String> menuMap = {
    0: '仅海外平台（如 Twitch）',
    1: '所有平台',
  };

  static ChatTranslateScope fromStorage(int? value) => value == allSites.storageValue ? allSites : overseasOnly;
}

/// 目标语言表，与官方 `bilibili/Index-Translate/inference/llm/call_api.py` 的 `LANG_NAMES` 保持一致。
class ChatTranslationLanguage {
  ChatTranslationLanguage._();

  static const String defaultCode = 'zh';

  static const Map<String, String> menuMap = {
    'zh': '简体中文',
    'en': '英语',
    'ja': '日语',
    'ko': '韩语',
    'fr': '法语',
    'de': '德语',
    'es': '西班牙语',
    'ru': '俄语',
  };

  static const Map<String, String> _apiNames = {
    'zh': '中文',
    'en': '英语',
    'ja': '日语',
    'ko': '韩语',
    'fr': '法语',
    'de': '德语',
    'es': '西班牙语',
    'ru': '俄语',
  };

  static bool isSupported(String code) => menuMap.containsKey(code);

  static String normalize(String? code) {
    if (code != null && isSupported(code)) {
      return code;
    }
    return defaultCode;
  }

  static String apiName(String code) => _apiNames[normalize(code)]!;
}

/// 哔哩哔哩 Index-Translate 官方支持的文本翻译模型。
class IndexTranslateModel {
  IndexTranslateModel._();

  static const String kDefaultModel = 'Index-Translate-2B';

  static const Map<String, String> menuMap = {
    'Index-Translate-2B': 'Index-Translate-2B（最快）',
    'Index-Translate-9B': 'Index-Translate-9B（均衡）',
    'Index-Translate-35B-A3B': 'Index-Translate-35B-A3B（高质量）',
  };

  static bool isSupported(String model) => menuMap.containsKey(model);

  static String normalize(String? model) {
    if (model != null && isSupported(model)) {
      return model;
    }
    return kDefaultModel;
  }
}

/// 单条消息的翻译状态。
enum ChatTranslationStatus {
  translating,
  translated,
  failed,
}

/// 挂在单条聊天消息上的翻译条目。
class ChatTranslationEntry {
  const ChatTranslationEntry({
    required this.status,
    required this.targetLang,
    required this.model,
    this.translatedText,
    this.errorMessage,
    this.manual = false,
  });

  final ChatTranslationStatus status;
  final String targetLang;
  final String model;
  final String? translatedText;
  final String? errorMessage;
  final bool manual;
}

/// 单次翻译请求的返回结果。
class ChatTranslationResult {
  const ChatTranslationResult({
    required this.ok,
    this.translatedText,
    this.fromCache = false,
    this.errorMessage,
    this.rateLimited = false,
    this.cancelled = false,
    this.retryAfterSeconds,
  });

  final bool ok;
  final String? translatedText;
  final bool fromCache;
  final String? errorMessage;
  final bool rateLimited;
  final bool cancelled;
  final int? retryAfterSeconds;
}
