import 'dart:collection';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:livecore/livecore.dart';

import 'douyin_qr_backend.dart';

/// Android / iOS / macOS / Windows 统一的 `InAppWebView` 宿主实现。
class DouyinQrBackendInAppWebView implements DouyinQrBackend {
  DouyinQrBackendInAppWebView(this._callbacks);

  /// 移动端桌面视口适配脚本：让抖音桌面端登录弹窗与滑块验证码在手机屏幕上可完整操作。
  static const String _desktopFitScript = r'''
(function () {
  if (window.top !== window) return;
  try {
    var head = document.head || document.documentElement;
    if (!head) return;
    var meta = document.querySelector('meta[name="viewport"]');
    if (!meta) {
      meta = document.createElement('meta');
      meta.setAttribute('name', 'viewport');
      head.appendChild(meta);
    }
    meta.setAttribute('content', 'width=1280, initial-scale=0.35, minimum-scale=0.2, maximum-scale=3.0, user-scalable=yes');
  } catch (_) {}
})();
''';

  /// 移动端使用桌面 UA，确保入口页直接渲染二维码而非跳往手机 App 唤起页。
  static const String _mobileDesktopUa = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  final DouyinQrBackendCallbacks _callbacks;
  final ValueNotifier<int> _mountGeneration = ValueNotifier<int>(0);

  InAppWebViewController? _webController;
  DouyinQrLoginConfig? _config;
  String _interceptScript = '';
  String _entryUrl = '';
  bool _readyToMount = false;
  bool _disposed = false;
  bool _interactive = false;
  int _startEpoch = 0;

  @override
  bool get isEmbeddedInPage => true;

  @override
  Future<void> start({
    required DouyinQrLoginConfig config,
    required String interceptScript,
    required String entryUrl,
  }) async {
    final epoch = ++_startEpoch;
    _config = config;
    _interceptScript = interceptScript;
    _entryUrl = entryUrl;

    if (Platform.isWindows) {
      final version = await WebViewEnvironment.getAvailableVersion();
      if (_disposed || epoch != _startEpoch) return;
      if (version == null || version.isEmpty) {
        _callbacks.onError(
          '未检测到 Microsoft Edge WebView2 运行时，请安装 WebView2 Runtime 后重试。',
        );
        return;
      }
    }

    await _clearDouyinCookies(config);
    if (_disposed || epoch != _startEpoch) return;

    _readyToMount = true;
    _mountGeneration.value += 1;
  }

  @override
  Future<void> reload({String? url}) async {
    final target = url ?? _entryUrl;
    if (url != null) {
      _entryUrl = url;
    }
    final controller = _webController;
    if (controller == null) {
      final cfg = _config;
      if (cfg != null) {
        await start(
          config: cfg,
          interceptScript: _interceptScript,
          entryUrl: target,
        );
      }
      return;
    }
    if (url != null) {
      await controller.loadUrl(
        urlRequest: URLRequest(url: WebUri(target)),
      );
    } else {
      await controller.reload();
    }
  }

  @override
  Future<void> setInteractive(bool interactive) async {
    _interactive = interactive;
    if (interactive && (Platform.isAndroid || Platform.isIOS)) {
      try {
        await _webController?.evaluateJavascript(source: _desktopFitScript);
      } catch (_) {}
    }
  }

  @override
  Future<List<DouyinQrCookie>> readCookies(DouyinQrLoginConfig config) async {
    final manager = CookieManager.instance();
    final collected = <DouyinQrCookie>[];
    for (final rawUrl in config.cookieUrls) {
      try {
        final uri = WebUri(rawUrl);
        final list = await manager.getCookies(url: uri);
        for (final cookie in list) {
          final value = cookie.value?.toString() ?? '';
          if (value.isEmpty) continue;
          final domain = (cookie.domain ?? '').trim().isNotEmpty ? cookie.domain!.trim() : uri.host;
          collected.add(
            DouyinQrCookie(
              name: cookie.name,
              value: value,
              domain: domain,
            ),
          );
        }
      } catch (_) {}
    }
    return collected;
  }

  @override
  Future<void> navigateForCookies(String url) async {
    final controller = _webController;
    if (controller == null) return;
    try {
      await controller.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
      await Future<void>.delayed(const Duration(milliseconds: 1200));
    } catch (_) {}
  }

  @override
  Widget buildView(BuildContext context, {required bool interactive}) {
    return ValueListenableBuilder<int>(
      valueListenable: _mountGeneration,
      builder: (context, gen, _) {
        if (!_readyToMount || _disposed || _config == null || _entryUrl.isEmpty) {
          return const SizedBox.shrink();
        }
        final isMobile = Platform.isAndroid || Platform.isIOS;
        final scripts = <UserScript>[
          UserScript(
            source: _interceptScript,
            injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
            forMainFrameOnly: false,
          ),
          if (isMobile)
            UserScript(
              source: _desktopFitScript,
              injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
              forMainFrameOnly: true,
            ),
        ];

        return InAppWebView(
          key: ValueKey<int>(gen),
          initialUrlRequest: URLRequest(url: WebUri(_entryUrl)),
          initialUserScripts: UnmodifiableListView<UserScript>(scripts),
          initialSettings: InAppWebViewSettings(
            javaScriptEnabled: true,
            domStorageEnabled: true,
            databaseEnabled: true,
            supportZoom: isMobile,
            builtInZoomControls: isMobile,
            displayZoomControls: false,
            useWideViewPort: isMobile,
            loadWithOverviewMode: isMobile,
            mediaPlaybackRequiresUserGesture: true,
            userAgent: isMobile ? _mobileDesktopUa : null,
          ),
          onWebViewCreated: (controller) {
            final activeConfig = _config;
            if (_disposed || activeConfig == null) return;
            _webController = controller;
            controller.addJavaScriptHandler(
              handlerName: activeConfig.bridgeHandlerName,
              callback: (args) {
                if (_disposed || args.isEmpty) return;
                final raw = args.first;
                if (raw is String && raw.isNotEmpty) {
                  _callbacks.onRawEvent(raw);
                }
              },
            );
          },
          onLoadStart: (_, __) {
            if (!_disposed) _callbacks.onLoadingChanged(true);
          },
          onLoadStop: (_, __) async {
            if (_disposed) return;
            _callbacks.onLoadingChanged(false);
            if (_interactive && isMobile) {
              try {
                await _webController?.evaluateJavascript(
                  source: _desktopFitScript,
                );
              } catch (_) {}
            }
          },
          onReceivedError: (_, request, error) {
            if (_disposed || request.isForMainFrame != true) return;
            // 不拼接 URL 或响应详情，避免泄露敏感参数。
            _callbacks.onError('官方登录页加载失败，请检查网络或切换备用入口。');
          },
          onRenderProcessGone: (_, __) {
            if (_disposed) return;
            _callbacks.onError('内置浏览器进程异常退出，请点击重试。');
          },
        );
      },
    );
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _webController = null;
    _mountGeneration.dispose();
  }

  Future<void> _clearDouyinCookies(DouyinQrLoginConfig config) async {
    final manager = CookieManager.instance();
    for (final rawUrl in config.cookieUrls) {
      try {
        await manager.deleteCookies(url: WebUri(rawUrl));
      } catch (_) {}
    }
  }
}
