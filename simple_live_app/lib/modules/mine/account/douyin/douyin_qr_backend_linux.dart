import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:livecore/livecore.dart';
import 'package:webkit_webview/webkit_webview.dart';

import 'douyin_qr_backend.dart';

/// Linux（X11 & Wayland）基于 `webkit_webview` (WebKitGTK) 的宿主实现。
///
/// 关键约束处理：
/// 1. `WebkitWindow.clearAll()` 为异步清理且立即返回，启动前需短暂停顿防竞态；
/// 2. `setApplicationNameForUserAgent` 为追加而非替换，保持原生 WebKitGTK UA；
/// 3. `headless` 实例不可中途取消隐藏，触发验证时主动关闭并弹出共享同进程
///    `WebKitWebContext` Cookie 容器的可见 `WebkitWindow`；
/// 4. `getAllCookies()` 仅返回当前页面 URI 的 Cookie，确认后需等待重定向或
///    主动跳转至 `cookieVerifyUrl` 再读取。
class DouyinQrBackendLinux implements DouyinQrBackend {
  DouyinQrBackendLinux(this._callbacks);

  final DouyinQrBackendCallbacks _callbacks;

  WebkitWebview? _webview;
  VoidCallback? _navListener;
  DouyinQrLoginConfig? _config;
  String _interceptScript = '';
  String _entryUrl = '';
  int _sessionToken = 0;
  final Set<WebkitWebview> _expectedCloseViews = <WebkitWebview>{};
  bool _disposed = false;
  bool _isInteractive = false;

  @override
  bool get isEmbeddedInPage => false;

  @override
  Future<void> start({
    required DouyinQrLoginConfig config,
    required String interceptScript,
    required String entryUrl,
  }) async {
    _config = config;
    _interceptScript = interceptScript;
    _entryUrl = entryUrl;
    _isInteractive = false;

    final token = ++_sessionToken;
    _closeCurrentIntentionally();

    try {
      await WebkitWindow.clearAll();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (_disposed || token != _sessionToken) return;

      await _spawnView(headless: true, url: entryUrl, token: token);
    } catch (_) {
      if (!_disposed && token == _sessionToken) {
        _callbacks.onError('启动 Linux WebKitGTK 登录环境失败，请确认系统已安装 libwebkit2gtk-4.1。');
      }
    }
  }

  @override
  Future<void> reload({String? url}) async {
    final target = url ?? _entryUrl;
    if (url != null) {
      _entryUrl = url;
    }
    final view = _webview;
    if (view == null) {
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
      view.launch(target);
    } else {
      await view.reload();
    }
  }

  @override
  Future<void> setInteractive(bool interactive) async {
    if (_disposed || _config == null) return;
    if (_isInteractive == interactive && _webview != null) return;

    _isInteractive = interactive;
    final token = ++_sessionToken;
    _closeCurrentIntentionally();

    try {
      await _spawnView(
        headless: !interactive,
        url: _entryUrl,
        token: token,
      );
    } catch (_) {
      if (!_disposed && token == _sessionToken) {
        _callbacks.onError('切换官方验证窗口失败，请点击重试。');
      }
    }
  }

  @override
  Future<List<DouyinQrCookie>> readCookies(DouyinQrLoginConfig config) async {
    final view = _webview;
    if (view == null) return const [];
    try {
      final cookies = await view.getAllCookies();
      final domains = config.cookieDomains.map((d) => d.toLowerCase()).toList(growable: false);
      return cookies
          .where((c) {
            if (c.value.isEmpty) return false;
            if (domains.isEmpty) return true;
            final domain = c.domain.toLowerCase();
            return domains.any((allowed) {
              final cleanAllowed = allowed.startsWith('.') ? allowed.substring(1) : allowed;
              return domain == cleanAllowed || domain.endsWith('.$cleanAllowed');
            });
          })
          .map(
            (c) => DouyinQrCookie(
              name: c.name,
              value: c.value,
              domain: c.domain,
            ),
          )
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> navigateForCookies(String url) async {
    final view = _webview;
    if (view == null) return;
    view.launch(url);
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    while (!_disposed && view == _webview && DateTime.now().isBefore(deadline)) {
      if (!view.isNavigating.value) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  @override
  Widget buildView(BuildContext context, {required bool interactive}) {
    return const SizedBox.shrink();
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _sessionToken += 1;
    _closeCurrentIntentionally();
  }

  Future<void> _spawnView({
    required bool headless,
    required String url,
    required int token,
  }) async {
    final view = await WebkitWindow.create(
      configuration: WebkitConfiguration(
        windowWidth: 1280,
        windowHeight: 720,
        title: '抖音官方登录',
        headless: headless,
        userScripts: [
          WebkitUserScript(
            source: _interceptScript,
            injectionTime: WebkitUserScriptInjectionTime.documentStart,
            forAllFrames: true,
          ),
        ],
      ),
    );
    if (_disposed || token != _sessionToken) {
      view.close();
      return;
    }

    _webview = view;
    void navListener() {
      if (_disposed || token != _sessionToken) return;
      _callbacks.onLoadingChanged(view.isNavigating.value);
    }

    _navListener = navListener;
    view.isNavigating.addListener(navListener);
    view.addOnWebMessageReceivedCallback((message) {
      if (_disposed || token != _sessionToken) return;
      if (message.isNotEmpty) {
        _callbacks.onRawEvent(message);
      }
    });
    view.setOnWebProcessTerminatedCallback((_) {
      if (_disposed || token != _sessionToken) return;
      _callbacks.onError('WebKitGTK 渲染进程异常退出，请点击重试。');
    });
    unawaited(
      view.onClose.then((_) {
        final expected = _expectedCloseViews.remove(view);
        if (_disposed || expected || token != _sessionToken) {
          return;
        }
        _webview = null;
        if (!headless) {
          _callbacks.onInteractiveWindowClosed();
        } else {
          _callbacks.onError('后台登录环境已关闭，请点击重试。');
        }
      }),
    );

    view.launch(url);
  }

  void _closeCurrentIntentionally() {
    final view = _webview;
    final listener = _navListener;
    _webview = null;
    _navListener = null;
    if (view == null) return;
    if (listener != null) {
      view.isNavigating.removeListener(listener);
    }
    _expectedCloseViews.add(view);
    try {
      view.close();
    } catch (_) {
      _expectedCloseViews.remove(view);
    }
  }
}
