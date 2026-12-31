import 'dart:io';

/// 应用内代理模式。
enum ProxyMode {
  off(0, '关闭（直连）'),
  system(1, '跟随系统代理'),
  custom(2, '自定义代理');

  const ProxyMode(this.storageValue, this.label);

  final int storageValue;
  final String label;

  static ProxyMode fromStorage(int? value) {
    return switch (value) {
      0 => ProxyMode.off,
      1 => ProxyMode.system,
      2 => ProxyMode.custom,
      _ => ProxyMode.system,
    };
  }
}

/// 自定义或检测到的上游代理协议。
enum ProxyProtocol {
  http(0, 'HTTP', 'http'),
  socks5(1, 'SOCKS5', 'socks5');

  const ProxyProtocol(this.storageValue, this.label, this.scheme);

  final int storageValue;
  final String label;
  final String scheme;

  static ProxyProtocol fromStorage(int? value) {
    return switch (value) {
      1 => ProxyProtocol.socks5,
      _ => ProxyProtocol.http,
    };
  }
}

/// 代理服务器端点描述（注意：`displayLabel` 与 `toString` 绝不含密码明文）。
class ProxyEndpoint {
  const ProxyEndpoint({
    required this.protocol,
    required this.host,
    required this.port,
    this.username = '',
    this.password = '',
  });

  final ProxyProtocol protocol;
  final String host;
  final int port;
  final String username;
  final String password;

  bool get hasAuth => username.isNotEmpty || password.isNotEmpty;

  bool get isValid => host.trim().isNotEmpty && port >= 1 && port <= 65535;

  /// 不含密码的安全展示文本。
  String get displayLabel {
    final normalizedHost = _formatHostForAuthority(host);
    final authPrefix = username.isNotEmpty ? '$username@' : '';
    return '${protocol.scheme}://$authPrefix$normalizedHost:$port';
  }

  /// 构造含可选认证信息的代理 URI 字符串（仅限在内存中传递给底层网络栈）。
  String toUriString({bool includeAuth = true}) {
    final normalizedHost = _formatHostForAuthority(host);
    final buffer = StringBuffer('${protocol.scheme}://');
    if (includeAuth && hasAuth) {
      buffer
        ..write(Uri.encodeComponent(username))
        ..write(':')
        ..write(Uri.encodeComponent(password))
        ..write('@');
    }
    buffer
      ..write(normalizedHost)
      ..write(':')
      ..write(port);
    return buffer.toString();
  }

  /// 解析 `http://user:pass@host:port`、`socks5://host:port`、`host:port` 等格式。
  static ProxyEndpoint? tryParse(
    String raw, {
    ProxyProtocol defaultProtocol = ProxyProtocol.http,
  }) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    var protocol = defaultProtocol;
    if (!trimmed.contains('://')) {
      trimmed = '${defaultProtocol.scheme}://$trimmed';
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) {
      return null;
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'http' || scheme == 'https') {
      protocol = ProxyProtocol.http;
    } else if (scheme == 'socks5' || scheme == 'socks5h' || scheme == 'socks') {
      protocol = ProxyProtocol.socks5;
    } else {
      return null;
    }
    final port = uri.hasPort ? uri.port : (scheme == 'https' ? 443 : 80);
    if (port < 1 || port > 65535) {
      return null;
    }
    var username = '';
    var password = '';
    if (uri.userInfo.isNotEmpty) {
      final sep = uri.userInfo.indexOf(':');
      if (sep >= 0) {
        username = Uri.decodeComponent(uri.userInfo.substring(0, sep));
        password = Uri.decodeComponent(uri.userInfo.substring(sep + 1));
      } else {
        username = Uri.decodeComponent(uri.userInfo);
      }
    }
    return ProxyEndpoint(
      protocol: protocol,
      host: uri.host,
      port: port,
      username: username,
      password: password,
    );
  }

  static String _formatHostForAuthority(String rawHost) {
    final bare = rawHost.trim().replaceAll('[', '').replaceAll(']', '');
    return bare.contains(':') ? '[$bare]' : bare;
  }

  @override
  bool operator ==(Object other) {
    return other is ProxyEndpoint &&
        other.protocol == protocol &&
        other.host == host &&
        other.port == port &&
        other.username == username &&
        other.password == password;
  }

  @override
  int get hashCode => Object.hash(protocol, host, port, username, password);

  @override
  String toString() => 'ProxyEndpoint($displayLabel)';
}

/// 纯函数路由与绕过策略（与 Rust `slive_core::proxy` 保持完全同口径）。
///
/// 应用内不做国内外域名分流：分流由用户的代理软件规则组完成；
/// 本策略仅保障回环、局域网私网、链路本地与显式绕过规则始终直连。
class ProxyRoutingPolicy {
  ProxyRoutingPolicy._();

  static final RegExp _digitsOnly = RegExp(r'^\d+$');
  static final RegExp _splitPattern = RegExp(r'[,;\s]+');

  /// 解析绕过规则列表（支持逗号、分号、空白与换行分隔，去重保序）。
  static List<String> parseBypassList(String raw) {
    if (raw.trim().isEmpty) {
      return const [];
    }
    final seen = <String>{};
    final result = <String>[];
    for (final token in raw.split(_splitPattern)) {
      final item = token.trim();
      if (item.isEmpty) {
        continue;
      }
      final key = item.toLowerCase();
      if (seen.add(key)) {
        result.add(item);
      }
    }
    return result;
  }

  /// 判定目标 URI 是否应走代理（`false` 表示直连）。
  static bool shouldProxyUri(
    Uri uri, {
    List<String> bypassHosts = const [],
  }) {
    final host = uri.host;
    if (host.isEmpty) {
      return false;
    }
    if (isAlwaysDirectHost(host)) {
      return false;
    }
    for (final pattern in bypassHosts) {
      if (matchesHostPattern(host, pattern)) {
        return false;
      }
    }
    return true;
  }

  /// 判定是否为始终直连的回环、局域网私网、链路本地或 mDNS 本地域名。
  static bool isAlwaysDirectHost(String rawHost) {
    final host = _normalizeHost(rawHost);
    if (host.isEmpty) {
      return true;
    }
    if (host == 'localhost' || host.endsWith('.localhost') || host.endsWith('.local')) {
      return true;
    }
    final ip = InternetAddress.tryParse(host);
    if (ip == null) {
      return false;
    }
    if (ip.type == InternetAddressType.IPv4) {
      return _isDirectIpv4(ip.rawAddress);
    }
    if (ip.type == InternetAddressType.IPv6) {
      return _isDirectIpv6(ip.rawAddress);
    }
    return false;
  }

  static bool _isDirectIpv4(List<int> bytes) {
    if (bytes.length != 4) {
      return false;
    }
    final a = bytes[0];
    final b = bytes[1];
    if (a == 0 || a == 127 || a == 10) {
      return true;
    }
    if (a == 172 && b >= 16 && b <= 31) {
      return true;
    }
    if (a == 192 && b == 168) {
      return true;
    }
    if (a == 169 && b == 254) {
      return true;
    }
    if (a == 100 && b >= 64 && b <= 127) {
      return true;
    }
    return false;
  }

  static bool _isDirectIpv6(List<int> bytes) {
    if (bytes.length != 16) {
      return false;
    }
    // :: (未指定) / ::1 (回环)
    final first15Zero = bytes.take(15).every((b) => b == 0);
    if (first15Zero && (bytes[15] == 0 || bytes[15] == 1)) {
      return true;
    }
    // IPv4-mapped IPv6 ::ffff:a.b.c.d
    final isMapped = bytes.take(10).every((b) => b == 0) && bytes[10] == 0xff && bytes[11] == 0xff;
    if (isMapped) {
      return _isDirectIpv4(bytes.sublist(12, 16));
    }
    final b0 = bytes[0];
    final b1 = bytes[1];
    // ULA fc00::/7
    if ((b0 & 0xfe) == 0xfc) {
      return true;
    }
    // link-local fe80::/10
    if (b0 == 0xfe && (b1 & 0xc0) == 0x80) {
      return true;
    }
    return false;
  }

  /// 匹配绕过规则：支持精确域名、`*.domain`、`.domain`、`<local>`、`*` 与前导 IP 通配。
  static bool matchesHostPattern(String rawHost, String rawPattern) {
    final host = _normalizeHost(rawHost);
    var pattern = rawPattern.trim().toLowerCase();
    if (host.isEmpty || pattern.isEmpty) {
      return false;
    }
    if (pattern == '*') {
      return true;
    }
    if (pattern == '<local>') {
      return !host.contains('.');
    }
    final schemeIdx = pattern.indexOf('://');
    if (schemeIdx >= 0) {
      pattern = pattern.substring(schemeIdx + 3);
    }
    final slashIdx = pattern.indexOf('/');
    if (slashIdx >= 0) {
      pattern = pattern.substring(0, slashIdx);
    }
    if (!pattern.startsWith('[')) {
      final lastColon = pattern.lastIndexOf(':');
      if (lastColon > 0) {
        final maybePort = pattern.substring(lastColon + 1);
        final maybeHost = pattern.substring(0, lastColon);
        if (_digitsOnly.hasMatch(maybePort) && !maybeHost.contains(':')) {
          pattern = maybeHost;
        }
      }
    }
    pattern = _normalizeHost(pattern);
    if (pattern.isEmpty) {
      return false;
    }
    if (pattern.endsWith('*')) {
      final prefix = pattern.substring(0, pattern.length - 1);
      return host.startsWith(prefix);
    }
    if (pattern.startsWith('*.')) {
      final suffix = pattern.substring(2);
      return host == suffix || host.endsWith('.$suffix');
    }
    if (pattern.startsWith('.')) {
      final suffix = pattern.substring(1);
      return host == suffix || host.endsWith('.$suffix');
    }
    return host == pattern;
  }

  static String _normalizeHost(String raw) {
    var s = raw.trim().toLowerCase();
    if (s.startsWith('[') && s.endsWith(']') && s.length >= 2) {
      s = s.substring(1, s.length - 1);
    }
    while (s.endsWith('.')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }
}

/// 系统代理检测快照。
class SystemProxySnapshot {
  const SystemProxySnapshot({
    this.endpoint,
    this.bypassHosts = const [],
    this.pacUrl,
    this.source = 'none',
  });

  final ProxyEndpoint? endpoint;
  final List<String> bypassHosts;
  final String? pacUrl;
  final String source;

  bool get hasPacOnly => endpoint == null && pacUrl != null && pacUrl!.trim().isNotEmpty;
}

/// 当前生效代理状态（供设置页与「我的」页面摘要展示）。
class ProxyEffectiveStatus {
  const ProxyEffectiveStatus({
    required this.mode,
    this.upstreamEndpoint,
    this.activeHttpProxyUrl,
    this.usingSocks5Bridge = false,
    this.pacUrl,
    this.source = 'direct',
    this.bypassHosts = const [],
    this.lastError,
  });

  final ProxyMode mode;
  final ProxyEndpoint? upstreamEndpoint;
  final String? activeHttpProxyUrl;
  final bool usingSocks5Bridge;
  final String? pacUrl;
  final String source;
  final List<String> bypassHosts;
  final String? lastError;

  bool get isProxying => activeHttpProxyUrl != null && activeHttpProxyUrl!.isNotEmpty;

  String get shortSummary {
    return switch (mode) {
      ProxyMode.off => '直连',
      ProxyMode.system => isProxying ? '跟随系统' : (pacUrl != null ? '仅 PAC（未生效）' : '跟随系统（直连）'),
      ProxyMode.custom => isProxying ? upstreamEndpoint?.protocol.label ?? '自定义' : '未配置',
    };
  }
}

/// 单链路连通性测试结果。
class ProxyProbeOutcome {
  const ProxyProbeOutcome({
    required this.ok,
    this.latencyMs,
    this.statusCode,
    this.error,
  });

  final bool ok;
  final int? latencyMs;
  final int? statusCode;
  final String? error;
}

/// 双链路（Dart HTTP + Rust livecore）连通性测试总结果。
class ProxyConnectivityResult {
  const ProxyConnectivityResult({
    required this.dart,
    required this.rust,
    required this.testedAt,
  });

  final ProxyProbeOutcome dart;
  final ProxyProbeOutcome rust;
  final DateTime testedAt;
}
