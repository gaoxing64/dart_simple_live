import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:livecore/livecore.dart';

import 'douyin_qr_backend_inappwebview.dart';
import 'douyin_qr_backend_linux.dart';

/// WebView 宿主向控制器上报的事件回调。
class DouyinQrBackendCallbacks {
  const DouyinQrBackendCallbacks({
    required this.onRawEvent,
    required this.onError,
    required this.onInteractiveWindowClosed,
    required this.onLoadingChanged,
  });

  /// 收到 JS 拦截脚本上报的原始 JSON（严禁打印明文）。
  final void Function(String rawJson) onRawEvent;

  /// 宿主层错误（如缺少 WebView2、渲染进程退出、启动异常）。
  final void Function(String message) onError;

  /// Linux 独立验证窗口被用户手动关闭时触发。
  final void Function() onInteractiveWindowClosed;

  /// 主页面加载状态变化。
  final void Function(bool isLoading) onLoadingChanged;
}

/// 跨五端一致的抖音官方登录页 WebView 宿主抽象。
abstract class DouyinQrBackend {
  /// 交互验证界面是否内嵌在当前 Flutter 页面内。
  ///
  /// - Android / iOS / macOS / Windows (`InAppWebView`): `true`
  /// - Linux (`webkit_webview` 独立 GTK 窗口): `false`
  bool get isEmbeddedInPage;

  /// 清理旧的抖音会话并启动后台官方登录页。
  Future<void> start({
    required DouyinQrLoginConfig config,
    required String interceptScript,
    required String entryUrl,
  });

  /// 重新加载当前页面（或切换到指定备用入口 [url]）。
  Future<void> reload({String? url});

  /// 切换后台二维码提取态与可交互官方验证态。
  Future<void> setInteractive(bool interactive);

  /// 读取抖音相关域名的 Cookie（包含 `HttpOnly`）。
  Future<List<DouyinQrCookie>> readCookies(DouyinQrLoginConfig config);

  /// 在确认登录后导航至目标域名以补齐 Cookie（主要适配 Linux WebKitGTK）。
  Future<void> navigateForCookies(String url);

  /// 构建内嵌 WebView 视图；非内嵌平台返回空占位组件。
  Widget buildView(BuildContext context, {required bool interactive});

  /// 释放所有底层 WebView 与监听器资源。
  Future<void> dispose();
}

/// 后端工厂签名，便于单元测试注入 Fake 后端。
typedef DouyinQrBackendFactory = DouyinQrBackend Function(
  DouyinQrBackendCallbacks callbacks,
);

/// 根据当前运行平台创建对应的抖音扫码登录 WebView 后端。
DouyinQrBackend createDouyinQrBackend(DouyinQrBackendCallbacks callbacks) {
  if (Platform.isLinux) {
    return DouyinQrBackendLinux(callbacks);
  }
  return DouyinQrBackendInAppWebView(callbacks);
}
