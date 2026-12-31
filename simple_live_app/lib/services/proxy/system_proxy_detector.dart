import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:simple_live_app/services/proxy/proxy_models.dart';
import 'package:win32/win32.dart';

/// 跨五端系统代理检测器。
class SystemProxyDetector {
  const SystemProxyDetector({
    this.channel = const MethodChannel('com.golive.app/proxy'),
  });

  final MethodChannel channel;

  Future<SystemProxySnapshot> detect() async {
    if (Platform.isWindows) {
      return _detectWindows();
    }
    if (Platform.isAndroid || Platform.isMacOS || Platform.isIOS) {
      return _detectViaMethodChannel();
    }
    if (Platform.isLinux) {
      return _detectLinux();
    }
    return detectFromEnvironment(Platform.environment);
  }

  SystemProxySnapshot _detectWindows() {
    try {
      final reg = _readWindowsInternetSettings();
      if (reg.endpoint != null || reg.hasPacOnly) {
        return reg;
      }
    } catch (_) {
      // 注册表不可读时回退环境变量
    }
    return detectFromEnvironment(Platform.environment);
  }

  Future<SystemProxySnapshot> _detectViaMethodChannel() async {
    try {
      final raw = await channel.invokeMapMethod<String, dynamic>('getSystemProxy');
      if (raw != null) {
        final snapshot = parseNativeProxyMap(raw, source: Platform.operatingSystem);
        if (snapshot.endpoint != null || snapshot.hasPacOnly) {
          return snapshot;
        }
      }
    } catch (_) {
      // 原生通道不可用或无配置时回退环境变量
    }
    return detectFromEnvironment(Platform.environment);
  }

  Future<SystemProxySnapshot> _detectLinux() async {
    final envSnapshot = detectFromEnvironment(Platform.environment);
    if (envSnapshot.endpoint != null) {
      return envSnapshot;
    }
    return _detectGnomeProxy();
  }

  Future<SystemProxySnapshot> _detectGnomeProxy() async {
    try {
      final mode = await _runGsettings(['get', 'org.gnome.system.proxy', 'mode']);
      final cleanMode = mode?.replaceAll("'", '').trim();
      if (cleanMode == 'auto') {
        final pac = await _runGsettings(['get', 'org.gnome.system.proxy', 'autoconfig-url']);
        final pacUrl = _stripQuotes(pac);
        if (pacUrl != null && pacUrl.isNotEmpty) {
          return SystemProxySnapshot(pacUrl: pacUrl, source: 'gnome-pac');
        }
      }
      if (cleanMode != 'manual') {
        return const SystemProxySnapshot();
      }
      final ignoreRaw = await _runGsettings(['get', 'org.gnome.system.proxy', 'ignore-hosts']);
      final bypass = _parseGsettingsList(ignoreRaw);

      final httpHost = _stripQuotes(await _runGsettings(['get', 'org.gnome.system.proxy.http', 'host']));
      final httpPort = int.tryParse((await _runGsettings(['get', 'org.gnome.system.proxy.http', 'port'])) ?? '');
      if (httpHost != null && httpHost.isNotEmpty && httpPort != null && httpPort >= 1 && httpPort <= 65535) {
        return SystemProxySnapshot(
          endpoint: ProxyEndpoint(protocol: ProxyProtocol.http, host: httpHost, port: httpPort),
          bypassHosts: bypass,
          source: 'gnome-http',
        );
      }

      final httpsHost = _stripQuotes(await _runGsettings(['get', 'org.gnome.system.proxy.https', 'host']));
      final httpsPort = int.tryParse((await _runGsettings(['get', 'org.gnome.system.proxy.https', 'port'])) ?? '');
      if (httpsHost != null && httpsHost.isNotEmpty && httpsPort != null && httpsPort >= 1 && httpsPort <= 65535) {
        return SystemProxySnapshot(
          endpoint: ProxyEndpoint(protocol: ProxyProtocol.http, host: httpsHost, port: httpsPort),
          bypassHosts: bypass,
          source: 'gnome-https',
        );
      }

      final socksHost = _stripQuotes(await _runGsettings(['get', 'org.gnome.system.proxy.socks', 'host']));
      final socksPort = int.tryParse((await _runGsettings(['get', 'org.gnome.system.proxy.socks', 'port'])) ?? '');
      if (socksHost != null && socksHost.isNotEmpty && socksPort != null && socksPort >= 1 && socksPort <= 65535) {
        return SystemProxySnapshot(
          endpoint: ProxyEndpoint(protocol: ProxyProtocol.socks5, host: socksHost, port: socksPort),
          bypassHosts: bypass,
          source: 'gnome-socks',
        );
      }
    } catch (_) {}
    return const SystemProxySnapshot();
  }

  Future<String?> _runGsettings(List<String> args) async {
    try {
      final result = await Process.run('gsettings', args).timeout(const Duration(milliseconds: 500));
      if (result.exitCode != 0) {
        return null;
      }
      return (result.stdout as String).trim();
    } catch (_) {
      return null;
    }
  }

  static String? _stripQuotes(String? raw) {
    if (raw == null) {
      return null;
    }
    final t = raw.trim();
    if (t.length >= 2 && ((t.startsWith("'") && t.endsWith("'")) || (t.startsWith('"') && t.endsWith('"')))) {
      return t.substring(1, t.length - 1).trim();
    }
    return t;
  }

  static List<String> _parseGsettingsList(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const [];
    }
    final inner = raw.replaceAll('[', '').replaceAll(']', '').replaceAll("'", '').replaceAll('"', '');
    return ProxyRoutingPolicy.parseBypassList(inner);
  }

  SystemProxySnapshot _readWindowsInternetSettings() {
    const subKeyPath = r'Software\Microsoft\Windows\CurrentVersion\Internet Settings';
    final phkResult = calloc<HANDLE>();
    final subKeyPtr = subKeyPath.toNativeUtf16();
    try {
      final status = RegOpenKeyEx(
        HKEY_CURRENT_USER,
        subKeyPtr,
        0,
        KEY_READ,
        phkResult,
      );
      if (status != ERROR_SUCCESS) {
        return const SystemProxySnapshot();
      }
      final hKey = phkResult.value;
      try {
        final proxyEnable = (_queryRegDword(hKey, 'ProxyEnable') ?? 0) != 0;
        final proxyServer = _queryRegString(hKey, 'ProxyServer');
        final proxyOverride = _queryRegString(hKey, 'ProxyOverride');
        final autoConfigUrl = _queryRegString(hKey, 'AutoConfigURL');
        return parseWindowsProxySettings(
          proxyEnable: proxyEnable,
          proxyServer: proxyServer,
          proxyOverride: proxyOverride,
          autoConfigUrl: autoConfigUrl,
        );
      } finally {
        RegCloseKey(hKey);
      }
    } finally {
      calloc.free(subKeyPtr);
      calloc.free(phkResult);
    }
  }

  int? _queryRegDword(int hKey, String valueName) {
    final namePtr = valueName.toNativeUtf16();
    final typePtr = calloc<DWORD>();
    final dataPtr = calloc<DWORD>();
    final sizePtr = calloc<DWORD>()..value = sizeOf<DWORD>();
    try {
      final status = RegQueryValueEx(
        hKey,
        namePtr,
        nullptr,
        typePtr,
        dataPtr.cast<BYTE>(),
        sizePtr,
      );
      if (status != ERROR_SUCCESS || typePtr.value != REG_DWORD) {
        return null;
      }
      return dataPtr.value;
    } finally {
      calloc.free(namePtr);
      calloc.free(typePtr);
      calloc.free(dataPtr);
      calloc.free(sizePtr);
    }
  }

  String? _queryRegString(int hKey, String valueName) {
    final namePtr = valueName.toNativeUtf16();
    final typePtr = calloc<DWORD>();
    final sizePtr = calloc<DWORD>();
    try {
      final probe = RegQueryValueEx(
        hKey,
        namePtr,
        nullptr,
        typePtr,
        nullptr,
        sizePtr,
      );
      if (probe != ERROR_SUCCESS || sizePtr.value <= 0) {
        return null;
      }
      if (typePtr.value != REG_SZ && typePtr.value != REG_EXPAND_SZ) {
        return null;
      }
      final byteLen = sizePtr.value;
      final buffer = calloc<BYTE>(byteLen);
      try {
        final read = RegQueryValueEx(
          hKey,
          namePtr,
          nullptr,
          typePtr,
          buffer,
          sizePtr,
        );
        if (read != ERROR_SUCCESS) {
          return null;
        }
        return buffer.cast<Utf16>().toDartString();
      } finally {
        calloc.free(buffer);
      }
    } finally {
      calloc.free(namePtr);
      calloc.free(typePtr);
      calloc.free(sizePtr);
    }
  }

  /// 纯函数：解析 Windows `Internet Settings` 注册表字段。
  ///
  /// 支持单地址（如 `127.0.0.1:7897`）与分协议（`http=127.0.0.1:7897;https=127.0.0.1:7897;socks=127.0.0.1:7898`），
  /// 优先选用 HTTP/HTTPS，其次 SOCKS5。
  static SystemProxySnapshot parseWindowsProxySettings({
    required bool proxyEnable,
    String? proxyServer,
    String? proxyOverride,
    String? autoConfigUrl,
  }) {
    final bypassHosts = ProxyRoutingPolicy.parseBypassList(proxyOverride ?? '');
    final cleanPac = autoConfigUrl?.trim();
    final pacUrl = (cleanPac != null && cleanPac.isNotEmpty) ? cleanPac : null;

    if (proxyEnable && proxyServer != null && proxyServer.trim().isNotEmpty) {
      final raw = proxyServer.trim();
      ProxyEndpoint? endpoint;
      if (raw.contains('=')) {
        final byScheme = <String, String>{};
        for (final entry in raw.split(';')) {
          final eq = entry.indexOf('=');
          if (eq <= 0) {
            continue;
          }
          final key = entry.substring(0, eq).trim().toLowerCase();
          final value = entry.substring(eq + 1).trim();
          if (value.isNotEmpty) {
            byScheme[key] = value;
          }
        }
        if (byScheme.containsKey('https')) {
          endpoint = ProxyEndpoint.tryParse(byScheme['https']!, defaultProtocol: ProxyProtocol.http);
        }
        if (endpoint == null && byScheme.containsKey('http')) {
          endpoint = ProxyEndpoint.tryParse(byScheme['http']!, defaultProtocol: ProxyProtocol.http);
        }
        if (endpoint == null && byScheme.containsKey('socks')) {
          endpoint = ProxyEndpoint.tryParse(byScheme['socks']!, defaultProtocol: ProxyProtocol.socks5);
        }
      } else {
        endpoint = ProxyEndpoint.tryParse(raw, defaultProtocol: ProxyProtocol.http);
      }

      if (endpoint != null && endpoint.isValid) {
        return SystemProxySnapshot(
          endpoint: endpoint,
          bypassHosts: bypassHosts,
          pacUrl: pacUrl,
          source: 'windows-registry',
        );
      }
    }

    if (pacUrl != null) {
      return SystemProxySnapshot(
        bypassHosts: bypassHosts,
        pacUrl: pacUrl,
        source: 'windows-pac',
      );
    }
    return const SystemProxySnapshot();
  }

  /// 纯函数：解析 Android / macOS / iOS 原生通道返回的系统代理映射。
  static SystemProxySnapshot parseNativeProxyMap(
    Map<dynamic, dynamic> raw, {
    required String source,
  }) {
    final bypassRaw = raw['bypass'] ?? raw['excludeList'] ?? raw['nonProxyHosts'];
    final bypassHosts = switch (bypassRaw) {
      final List<dynamic> list => list.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList(),
      final String s => ProxyRoutingPolicy.parseBypassList(s),
      _ => const <String>[],
    };
    final pacRaw = raw['pacUrl']?.toString().trim();
    final pacUrl = (pacRaw != null && pacRaw.isNotEmpty) ? pacRaw : null;

    final httpHost = raw['httpHost']?.toString().trim();
    final httpPort = int.tryParse(raw['httpPort']?.toString() ?? '');
    if (httpHost != null && httpHost.isNotEmpty && httpPort != null && httpPort >= 1 && httpPort <= 65535) {
      return SystemProxySnapshot(
        endpoint: ProxyEndpoint(
          protocol: ProxyProtocol.http,
          host: httpHost,
          port: httpPort,
        ),
        bypassHosts: bypassHosts,
        pacUrl: pacUrl,
        source: source,
      );
    }

    final httpsHost = raw['httpsHost']?.toString().trim();
    final httpsPort = int.tryParse(raw['httpsPort']?.toString() ?? '');
    if (httpsHost != null && httpsHost.isNotEmpty && httpsPort != null && httpsPort >= 1 && httpsPort <= 65535) {
      return SystemProxySnapshot(
        endpoint: ProxyEndpoint(
          protocol: ProxyProtocol.http,
          host: httpsHost,
          port: httpsPort,
        ),
        bypassHosts: bypassHosts,
        pacUrl: pacUrl,
        source: source,
      );
    }

    final socksHost = raw['socksHost']?.toString().trim();
    final socksPort = int.tryParse(raw['socksPort']?.toString() ?? '');
    if (socksHost != null && socksHost.isNotEmpty && socksPort != null && socksPort >= 1 && socksPort <= 65535) {
      return SystemProxySnapshot(
        endpoint: ProxyEndpoint(
          protocol: ProxyProtocol.socks5,
          host: socksHost,
          port: socksPort,
        ),
        bypassHosts: bypassHosts,
        pacUrl: pacUrl,
        source: source,
      );
    }

    if (pacUrl != null) {
      return SystemProxySnapshot(
        bypassHosts: bypassHosts,
        pacUrl: pacUrl,
        source: '$source-pac',
      );
    }
    return const SystemProxySnapshot();
  }

  /// 纯函数：从环境变量读取代理配置（`HTTPS_PROXY` / `HTTP_PROXY` / `ALL_PROXY` / `NO_PROXY`）。
  static SystemProxySnapshot detectFromEnvironment(Map<String, String> env) {
    String? pick(List<String> keys) {
      for (final key in keys) {
        final v = env[key]?.trim();
        if (v != null && v.isNotEmpty) {
          return v;
        }
      }
      return null;
    }

    final bypassRaw = pick(['NO_PROXY', 'no_proxy']) ?? '';
    final bypassHosts = ProxyRoutingPolicy.parseBypassList(bypassRaw);

    final rawProxy = pick([
      'HTTPS_PROXY',
      'https_proxy',
      'HTTP_PROXY',
      'http_proxy',
      'ALL_PROXY',
      'all_proxy',
    ]);
    if (rawProxy == null) {
      return const SystemProxySnapshot();
    }
    final endpoint = ProxyEndpoint.tryParse(rawProxy, defaultProtocol: ProxyProtocol.http);
    if (endpoint == null || !endpoint.isValid) {
      return const SystemProxySnapshot();
    }
    return SystemProxySnapshot(
      endpoint: endpoint,
      bypassHosts: bypassHosts,
      source: 'env',
    );
  }
}
