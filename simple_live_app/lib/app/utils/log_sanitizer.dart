import 'dart:convert';

/// 集中脱敏工具：用于在日志、异常摘要、调试面板及崩溃上报前剔除敏感凭证。
class LogSanitizer {
  LogSanitizer._();

  static const String redacted = '[REDACTED]';
  static const String urlRedacted = 'REDACTED';

  /// 敏感 HTTP Header 键（统一小写）。
  static const Set<String> _sensitiveHeaderKeys = {
    'cookie',
    'set-cookie',
    'authorization',
    'proxy-authorization',
    'x-auth-token',
    'x-csrf-token',
    'x-xsrf-token',
    'x-api-key',
    'x-golive-sync-token',
    'bili-ticket',
  };

  /// 敏感 URL 查询参数名（统一小写）。
  static final RegExp _sensitiveQueryKeyPattern = RegExp(
    r'^(?:token|secret|sign|signature|sig|wssecret|wstime|key|apikey|api_key|'
    r'auth|auth_key|cookie|sessdata|bili_jct|dedeuserid|visitor_st|'
    r'acfun\.api\.visitor_st|ltp0|dy_did|ticket|access_token|refresh_token|'
    r'password|passwd|pwd|code)$',
    caseSensitive: false,
  );

  /// 敏感 JSON / Map 键名（归一化为小写并移除下划线/连字符后匹配）。
  static const Set<String> _sensitiveFieldKeys = {
    'cookie',
    'cookies',
    'setcookie',
    'credential',
    'credentials',
    'password',
    'passwd',
    'pwd',
    'passphrase',
    'ltp0',
    'dydid',
    'token',
    'accesstoken',
    'refreshtoken',
    'authorization',
    'proxyauthorization',
    'secret',
    'sessdata',
    'bilijct',
    'biliticket',
    'webdavuri',
    'webdavuser',
    'webdavpassword',
    'kwebdavpassword',
    'bilibilicookie',
    'douyincookie',
    'douyucookie',
    'douyudydid',
    'douyultp0',
    'synctoken',
    'proxyuser',
    'proxyusername',
    'proxypassword',
    'proxyauth',
  };

  static final RegExp _urlInTextPattern = RegExp(
    r'(?:https?|socks5h?)://[^\s\])">,}]+',
    caseSensitive: false,
  );

  static final RegExp _headerLinePattern = RegExp(
    r'(^|[\s{,])["'
    "'"
    r']?(cookie|set-cookie|authorization|proxy-authorization|'
    r'x-auth-token|x-csrf-token|x-xsrf-token|x-golive-sync-token|bili-ticket)["'
    "'"
    r']?\s*[:=]\s*([^\r\n,}]+)',
    caseSensitive: false,
  );

  static final RegExp _cookieKvPattern = RegExp(
    r'\b(SESSDATA|bili_jct|DedeUserID(?:__ckMd5)?|bili_ticket|buvid[34]|'
    r'acf_auth|acf_did|acf_stk|acf_ltkid|LTP0|dy_did|sessionid(?:_ss)?|'
    r'ttwid|passport_csrf_token|odin_tt|sid_guard|uid_tt|access_token|'
    r'refresh_token)\s*=\s*[^;\s,&"'
    "'"
    r'\]})]+',
    caseSensitive: false,
  );

  static final RegExp _jsonSensitiveKvPattern = RegExp(
    r'(["'
    "'"
    r'](?:cookie|credential|password|passwd|passphrase|ltp0|dy_did|'
    r'access_token|refresh_token|authorization|secret|webdavpassword|kwebdavpassword|'
    r'proxy_?user(?:name)?|proxy_?password|proxy_?auth|'
    r'sync_token|token)["'
    "'"
    r']\s*:\s*)(?:"(?:\\.|[^"\\])*"|'
    r"'(?:\\.|[^'\\])*')",
    caseSensitive: false,
  );

  static final RegExp _relayPathTokenPattern = RegExp(
    r'/s/[A-Za-z0-9\-_]{8,}(?:\.flv)?',
  );

  /// 脱敏 HTTP 请求/响应头。
  static Map<String, dynamic> redactHeaders(Map<dynamic, dynamic> headers) {
    final result = <String, dynamic>{};
    headers.forEach((rawKey, value) {
      final key = rawKey.toString();
      if (_sensitiveHeaderKeys.contains(key.toLowerCase())) {
        result[key] = redacted;
      } else {
        result[key] = value is String ? redactText(value) : value;
      }
    });
    return result;
  }

  /// 脱敏 URL 中的 userinfo（账密）、中转会话 token 以及敏感 query 参数。
  static String redactUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || !uri.hasScheme) {
      return redactText(rawUrl);
    }
    var sanitized = uri;
    if (sanitized.userInfo.isNotEmpty) {
      sanitized = sanitized.replace(userInfo: urlRedacted);
    }
    if (sanitized.path.contains('/s/')) {
      final cleanPath = sanitized.path.replaceAll(_relayPathTokenPattern, '/s/$urlRedacted.flv');
      if (cleanPath != sanitized.path) {
        sanitized = sanitized.replace(path: cleanPath);
      }
    }
    if (sanitized.hasQuery) {
      final nextQuery = <String, dynamic>{};
      var changed = false;
      sanitized.queryParametersAll.forEach((key, values) {
        if (_isSensitiveQueryKey(key)) {
          nextQuery[key] = urlRedacted;
          changed = true;
        } else {
          nextQuery[key] = values.length == 1 ? values.first : values;
        }
      });
      if (changed) {
        sanitized = sanitized.replace(queryParameters: nextQuery);
      }
    }
    return sanitized.toString();
  }

  /// 脱敏查询参数 Map。
  static Map<String, dynamic> redactQueryParameters(Map<dynamic, dynamic> query) {
    final result = <String, dynamic>{};
    query.forEach((rawKey, value) {
      final key = rawKey.toString();
      if (_isSensitiveQueryKey(key)) {
        result[key] = redacted;
      } else if (value is String) {
        result[key] = redactText(value);
      } else {
        result[key] = value;
      }
    });
    return result;
  }

  /// 递归脱敏 JSON / Map / List / String 对象。
  static dynamic redactJsonValue(dynamic value, {int depth = 0}) {
    if (depth > 8 || value == null) {
      return value;
    }
    if (value is Map) {
      final out = <String, dynamic>{};
      value.forEach((rawKey, v) {
        final key = rawKey.toString();
        if (_isSensitiveFieldKey(key)) {
          out[key] = redacted;
        } else {
          out[key] = redactJsonValue(v, depth: depth + 1);
        }
      });
      return out;
    }
    if (value is List) {
      return value.map((e) => redactJsonValue(e, depth: depth + 1)).toList();
    }
    if (value is String) {
      final trimmed = value.trim();
      if ((trimmed.startsWith('{') && trimmed.endsWith('}')) || (trimmed.startsWith('[') && trimmed.endsWith(']'))) {
        try {
          final decoded = jsonDecode(trimmed);
          return jsonEncode(redactJsonValue(decoded, depth: depth + 1));
        } catch (_) {
          // 非合法 JSON，走文本脱敏兜底
        }
      }
      return redactText(value);
    }
    return value;
  }

  /// 脱敏任意日志文本，尽量保留排障结构但移除明文凭证与签名。
  static String redactText(String input) {
    if (input.isEmpty) {
      return input;
    }
    var out = input;
    out = out.replaceAllMapped(_urlInTextPattern, (match) {
      final raw = match.group(0)!;
      final uri = Uri.tryParse(raw);
      if (uri == null || !uri.hasScheme) {
        return raw;
      }
      var changed = false;
      var next = uri;
      if (next.userInfo.isNotEmpty) {
        next = next.replace(userInfo: urlRedacted);
        changed = true;
      }
      if (next.path.contains('/s/')) {
        final cleanPath = next.path.replaceAll(_relayPathTokenPattern, '/s/$urlRedacted.flv');
        if (cleanPath != next.path) {
          next = next.replace(path: cleanPath);
          changed = true;
        }
      }
      if (next.hasQuery) {
        final nextQuery = <String, dynamic>{};
        var queryChanged = false;
        next.queryParametersAll.forEach((key, values) {
          if (_isSensitiveQueryKey(key)) {
            nextQuery[key] = urlRedacted;
            queryChanged = true;
            changed = true;
          } else {
            nextQuery[key] = values.length == 1 ? values.first : values;
          }
        });
        if (queryChanged) {
          next = next.replace(queryParameters: nextQuery);
        }
      }
      return changed ? next.toString() : raw;
    });
    out = out.replaceAllMapped(_jsonSensitiveKvPattern, (m) => '${m.group(1)}"$redacted"');
    out = out.replaceAllMapped(_headerLinePattern, (m) => '${m.group(1)}${m.group(2)}: $redacted');
    out = out.replaceAllMapped(_cookieKvPattern, (m) => '${m.group(1)}=$redacted');
    out = out.replaceAll(_relayPathTokenPattern, '/s/$urlRedacted.flv');
    return out;
  }

  /// 生成不可逆的短摘要标记（用于中转会话等需要区分但不应泄露原值的日志）。
  static String shortTag(String value) {
    if (value.isEmpty) {
      return 'empty';
    }
    var hash = 0x811c9dc5;
    for (final codeUnit in value.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  /// 从错误对象中提取适合展示/记录的脱敏文本。
  static String sanitizeError(Object error) => redactText(error.toString());

  static bool _isSensitiveQueryKey(String key) {
    if (_sensitiveQueryKeyPattern.hasMatch(key)) {
      return true;
    }
    final lower = key.toLowerCase();
    return lower.contains('token') ||
        lower.contains('secret') ||
        lower.contains('sessdata') ||
        lower.contains('cookie') ||
        lower.contains('password');
  }

  static bool _isSensitiveFieldKey(String key) {
    final normalized = key.toLowerCase().replaceAll(RegExp(r'[-_]'), '');
    if (_sensitiveFieldKeys.contains(normalized)) {
      return true;
    }
    return normalized.endsWith('cookie') ||
        normalized.endsWith('password') ||
        normalized.endsWith('passwd') ||
        normalized.endsWith('passphrase') ||
        normalized.endsWith('token') ||
        normalized.endsWith('secret') ||
        normalized.endsWith('credential');
  }
}
