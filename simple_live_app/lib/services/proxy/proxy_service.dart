import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/event_bus.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';
import 'package:simple_live_app/requests/http_client.dart' as app_http;
import 'package:simple_live_app/services/proxy/local_socks5_bridge.dart';
import 'package:simple_live_app/services/proxy/proxy_models.dart';
import 'package:simple_live_app/services/proxy/system_proxy_detector.dart';
import 'package:simple_live_app/services/secure_vault_service.dart';

typedef RustProxySetter = FutureOr<void> Function(
  String? proxyUrl,
  List<String> bypassHosts,
);

/// 全局代理调度服务：统一协调 Dart HTTP、Rust `livecore` HTTP/WS/TCP、`libmpv` 播放器与本地 SOCKS5 桥接。
class ProxyService extends GetxService with WidgetsBindingObserver {
  ProxyService({
    SystemProxyDetector? detector,
    RustProxySetter? rustProxySetter,
  })  : _detector = detector ?? const SystemProxyDetector(),
        _rustProxySetter = rustProxySetter ?? ((url, bypass) => setHttpProxy(proxyUrl: url, bypassHosts: bypass));

  static ProxyService get instance => Get.find<ProxyService>();
  static ProxyService? get maybeInstance => Get.isRegistered<ProxyService>() ? Get.find<ProxyService>() : null;

  final SystemProxyDetector _detector;
  final RustProxySetter _rustProxySetter;

  LocalHttpToSocks5Bridge? _bridge;
  ProxyEndpoint? _bridgeUpstream;
  bool _httpOverridesInstalled = false;
  bool _observerAttached = false;
  bool _applying = false;
  bool _reapplyPending = false;
  String? _activeProxyUri;
  ProxyEndpoint? _activeProxyEndpoint;
  List<String> _activeBypassHosts = const [];

  final Rx<ProxyEffectiveStatus> effectiveStatus = const ProxyEffectiveStatus(
    mode: ProxyMode.system,
  ).obs;

  final Rx<SystemProxySnapshot> lastSystemSnapshot = const SystemProxySnapshot().obs;

  final RxBool isRefreshing = false.obs;

  String? get activeHttpProxyUrl => _activeProxyUri;
  List<String> get activeBypassHosts => _activeBypassHosts;

  /// 安装全局 `HttpOverrides` 并应用持久化代理配置。
  Future<void> init() async {
    if (!_httpOverridesInstalled) {
      HttpOverrides.global = _AppHttpOverrides(this, HttpOverrides.current);
      _httpOverridesInstalled = true;
    }
    if (!_observerAttached) {
      WidgetsBinding.instance.addObserver(this);
      _observerAttached = true;
    }
    await apply();
  }

  @override
  void onClose() {
    if (_observerAttached) {
      WidgetsBinding.instance.removeObserver(this);
      _observerAttached = false;
    }
    unawaited(_stopBridge());
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      return;
    }
    if (!Get.isRegistered<AppSettingsController>()) {
      return;
    }
    final mode = ProxyMode.fromStorage(AppSettingsController.instance.proxyMode.value);
    if (mode == ProxyMode.system) {
      unawaited(apply());
    }
  }

  /// 读取当前配置与系统状态，重新应用到全部 4 条网络栈。
  Future<ProxyEffectiveStatus> apply({bool forceRedetectSystem = false}) async {
    if (_applying) {
      _reapplyPending = true;
      return effectiveStatus.value;
    }
    _applying = true;
    isRefreshing.value = true;
    try {
      do {
        _reapplyPending = false;
        await _applyOnce(forceRedetectSystem: forceRedetectSystem);
      } while (_reapplyPending);
    } finally {
      _applying = false;
      isRefreshing.value = false;
    }
    return effectiveStatus.value;
  }

  Future<void> _applyOnce({required bool forceRedetectSystem}) async {
    final settings = Get.isRegistered<AppSettingsController>() ? AppSettingsController.instance : null;
    final mode = ProxyMode.fromStorage(settings?.proxyMode.value);
    final userBypass = ProxyRoutingPolicy.parseBypassList(settings?.proxyBypass.value ?? '');

    ProxyEndpoint? upstream;
    List<String> bypassHosts = userBypass;
    String? pacUrl;
    String source = 'direct';
    String? lastError;

    switch (mode) {
      case ProxyMode.off:
        source = 'direct';
        break;
      case ProxyMode.system:
        final snapshot = await _detector.detect();
        lastSystemSnapshot.value = snapshot;
        upstream = snapshot.endpoint;
        pacUrl = snapshot.pacUrl;
        source = snapshot.source;
        bypassHosts = _mergeBypassLists(snapshot.bypassHosts, userBypass);
        break;
      case ProxyMode.custom:
        source = 'custom';
        final host = settings?.proxyHost.value.trim() ?? '';
        final port = settings?.proxyPort.value ?? 0;
        final protocol = ProxyProtocol.fromStorage(settings?.proxyType.value);
        final creds = SecureVaultService.maybeInstance?.getProxyCredentials() ?? const ProxyCredentials();
        if (host.isNotEmpty && port >= 1 && port <= 65535) {
          upstream = ProxyEndpoint(
            protocol: protocol,
            host: host,
            port: port,
            username: creds.username,
            password: creds.password,
          );
        }
        break;
    }

    ProxyEndpoint? effectiveHttpEndpoint;
    var usingBridge = false;

    if (upstream != null && upstream.isValid) {
      if (upstream.protocol == ProxyProtocol.socks5) {
        try {
          effectiveHttpEndpoint = await _ensureBridgeFor(upstream);
          usingBridge = true;
        } catch (e) {
          lastError = '启动本地 SOCKS5 桥接失败：${LogSanitizer.sanitizeError(e)}';
          Log.w(lastError);
          await _stopBridge();
        }
      } else {
        await _stopBridge();
        effectiveHttpEndpoint = upstream;
      }
    } else {
      await _stopBridge();
    }

    final nextProxyUri = effectiveHttpEndpoint?.toUriString();
    final changed = nextProxyUri != _activeProxyUri || !_listEquals(bypassHosts, _activeBypassHosts);

    _activeProxyEndpoint = effectiveHttpEndpoint;
    _activeProxyUri = nextProxyUri;
    _activeBypassHosts = List<String>.unmodifiable(bypassHosts);

    try {
      await _rustProxySetter(nextProxyUri, _activeBypassHosts);
    } catch (e) {
      lastError = '同步 Rust 代理失败：${LogSanitizer.sanitizeError(e)}';
      Log.w(lastError);
    }

    if (changed) {
      app_http.HttpClient.instance.resetAdapter();
      EventBus.instance.emit(EventBus.kProxyChanged, nextProxyUri ?? '');
    }

    final status = ProxyEffectiveStatus(
      mode: mode,
      upstreamEndpoint: upstream,
      activeHttpProxyUrl: nextProxyUri,
      usingSocks5Bridge: usingBridge,
      pacUrl: pacUrl,
      source: source,
      bypassHosts: _activeBypassHosts,
      lastError: lastError,
    );
    effectiveStatus.value = status;
    Log.i(
      '代理配置已应用: mode=${mode.name}, source=$source, '
      'upstream=${upstream?.displayLabel ?? 'direct'}, '
      'bridge=$usingBridge, bypass=${_activeBypassHosts.length}',
    );
  }

  Future<ProxyEndpoint> _ensureBridgeFor(ProxyEndpoint upstream) async {
    final existing = _bridge;
    if (existing != null && existing.isRunning && _bridgeUpstream == upstream) {
      return existing.localEndpoint!;
    }
    await _stopBridge();
    final bridge = LocalHttpToSocks5Bridge(upstream: upstream);
    final local = await bridge.start();
    _bridge = bridge;
    _bridgeUpstream = upstream;
    return local;
  }

  Future<void> _stopBridge() async {
    final bridge = _bridge;
    _bridge = null;
    _bridgeUpstream = null;
    if (bridge != null) {
      await bridge.stop();
    }
  }

  /// 为 `dart:io` `HttpClient` 返回代理指令（`DIRECT` 或 `PROXY host:port`）。
  String findDartProxy(Uri uri) {
    final endpoint = _activeProxyEndpoint;
    if (endpoint == null) {
      return 'DIRECT';
    }
    if (!ProxyRoutingPolicy.shouldProxyUri(uri, bypassHosts: _activeBypassHosts)) {
      return 'DIRECT';
    }
    final formattedHost =
        endpoint.host.contains(':') && !endpoint.host.startsWith('[') ? '[${endpoint.host}]' : endpoint.host;
    return 'PROXY $formattedHost:${endpoint.port}';
  }

  /// 为 `dart:io` `HttpClient` 提供代理认证凭据（仅在匹配当前活跃代理时返回）。
  Future<bool> authenticateDartProxy(
    HttpClient client,
    String host,
    int port,
    String scheme,
    String? realm,
  ) async {
    if (scheme.isNotEmpty && scheme.toLowerCase() != 'basic') {
      return false;
    }
    final endpoint = _activeProxyEndpoint;
    if (endpoint == null || !endpoint.hasAuth) {
      return false;
    }
    if (endpoint.port != port) {
      return false;
    }
    final normA = host.replaceAll('[', '').replaceAll(']', '').toLowerCase();
    final normB = endpoint.host.replaceAll('[', '').replaceAll(']', '').toLowerCase();
    if (normA != normB) {
      return false;
    }
    client.addProxyCredentials(
      host,
      port,
      realm ?? '',
      HttpClientBasicCredentials(endpoint.username, endpoint.password),
    );
    return true;
  }

  /// 为 `libmpv` 解析指定媒体 URL 的 `http-proxy` 属性值（直连/本地回环中转返回 `""`）。
  String resolvePlayerProxyForUrl(String url) {
    final proxyUri = _activeProxyUri;
    if (proxyUri == null || proxyUri.isEmpty) {
      return '';
    }
    final parsed = Uri.tryParse(url);
    if (parsed == null) {
      return '';
    }
    if (!ProxyRoutingPolicy.shouldProxyUri(parsed, bypassHosts: _activeBypassHosts)) {
      return '';
    }
    return proxyUri;
  }

  /// 测试当前生效代理访问 Twitch 的双链路连通性（Dart HTTP + Rust `livecore`）。
  Future<ProxyConnectivityResult> testConnectivity() async {
    final results = await Future.wait([
      _probeDartTwitch(),
      _probeRustTwitch(),
    ]);
    return ProxyConnectivityResult(
      dart: results[0],
      rust: results[1],
      testedAt: DateTime.now(),
    );
  }

  Future<ProxyProbeOutcome> _probeDartTwitch() async {
    final sw = Stopwatch()..start();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final request =
          await client.getUrl(Uri.parse('https://www.twitch.tv/robots.txt')).timeout(const Duration(seconds: 12));
      request.headers.set(HttpHeaders.userAgentHeader, 'Mozilla/5.0 Golive');
      final response = await request.close().timeout(const Duration(seconds: 12));
      await response.drain<void>();
      sw.stop();
      final status = response.statusCode;
      if (status >= 200 && status < 400) {
        return ProxyProbeOutcome(
          ok: true,
          latencyMs: sw.elapsedMilliseconds,
          statusCode: status,
        );
      }
      return ProxyProbeOutcome(
        ok: false,
        latencyMs: sw.elapsedMilliseconds,
        statusCode: status,
        error: 'HTTP $status',
      );
    } on TimeoutException {
      sw.stop();
      return ProxyProbeOutcome(
        ok: false,
        latencyMs: sw.elapsedMilliseconds,
        error: '连接超时',
      );
    } catch (e) {
      sw.stop();
      return ProxyProbeOutcome(
        ok: false,
        latencyMs: sw.elapsedMilliseconds,
        error: LogSanitizer.sanitizeError(e),
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<ProxyProbeOutcome> _probeRustTwitch() async {
    final sw = Stopwatch()..start();
    try {
      final twitch = Sites.allSites['twitch']?.liveSite;
      if (twitch == null) {
        return const ProxyProbeOutcome(
          ok: false,
          error: '未找到 Twitch 站点实例',
        );
      }
      await twitch.getRecommendRooms(page: 1).timeout(const Duration(seconds: 12));
      sw.stop();
      return ProxyProbeOutcome(
        ok: true,
        latencyMs: sw.elapsedMilliseconds,
        statusCode: 200,
      );
    } on TimeoutException {
      sw.stop();
      return ProxyProbeOutcome(
        ok: false,
        latencyMs: sw.elapsedMilliseconds,
        error: '连接超时',
      );
    } catch (e) {
      sw.stop();
      return ProxyProbeOutcome(
        ok: false,
        latencyMs: sw.elapsedMilliseconds,
        error: LogSanitizer.sanitizeError(e),
      );
    }
  }

  static List<String> _mergeBypassLists(List<String> systemList, List<String> userList) {
    final seen = <String>{};
    final out = <String>[];
    for (final item in [...systemList, ...userList]) {
      final clean = item.trim();
      if (clean.isEmpty) {
        continue;
      }
      if (seen.add(clean.toLowerCase())) {
        out.add(clean);
      }
    }
    return out;
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }
}

class _AppHttpOverrides extends HttpOverrides {
  _AppHttpOverrides(this._service, this._previous);

  final ProxyService _service;
  final HttpOverrides? _previous;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = _previous?.createHttpClient(context) ?? super.createHttpClient(context);
    client.findProxy = _service.findDartProxy;
    client.authenticateProxy = (String host, int port, String scheme, String? realm) {
      return _service.authenticateDartProxy(client, host, port, scheme, realm);
    };
    return client;
  }
}
