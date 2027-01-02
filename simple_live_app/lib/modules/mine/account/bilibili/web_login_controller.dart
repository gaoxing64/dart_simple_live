import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/controller/base_controller.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/models/db/account.dart';
import 'package:simple_live_app/routes/route_path.dart';
import 'package:simple_live_app/services/platform_service.dart';

class BiliBiliWebLoginController extends BaseController {
  Account account = AppRouter.currentArguments as Account;
  InAppWebViewController? webViewController;
  final CookieManager cookieManager = CookieManager.instance();

  /// 清理指定平台在 WebView CookieStore 中残留的登录 Cookie。
  static Future<void> clearSiteWebCookies(String siteId) async {
    if (siteId != Constant.kBiliBili) {
      return;
    }
    try {
      final manager = CookieManager.instance();
      await manager.deleteCookies(url: WebUri("https://bilibili.com"));
      await manager.deleteCookies(url: WebUri("https://www.bilibili.com"));
      await manager.deleteCookies(url: WebUri("https://m.bilibili.com"));
      await manager.deleteCookies(url: WebUri("https://passport.bilibili.com"));
    } catch (e) {
      Log.w("清理 WebView Cookie 失败: ${e.runtimeType}");
    }
  }

  void onWebViewCreated(InAppWebViewController controller) {
    webViewController = controller;
    webViewController!.loadUrl(
      urlRequest: URLRequest(
        url: WebUri("https://passport.bilibili.com/login"),
      ),
    );
  }

  void toQRLogin() async {
    await AppRouter.pushNamed(RoutePath.kAccountQRLogin, arguments: account);
    AppRouter.pop();
  }

  void onLoadStop(InAppWebViewController controller, Uri? uri) async {
    if (uri == null) {
      return;
    }
    if (uri.host == "m.bilibili.com") {
      logined();
    }
  }

  Future<bool> logined() async {
    try {
      var cookies = await cookieManager.getCookies(url: WebUri("https://bilibili.com"));
      if (cookies.isEmpty) {
        return false;
      }
      var cookieStr = cookies.map((e) => "${e.name}=${e.value}").join(";");
      var credential = jsonEncode({'cookie': cookieStr});

      var res = await PlatformService.instance.accountLogin(
        account.copyWith(
          credential: credential,
        ),
      );
      await clearSiteWebCookies(account.siteId);
      if (res == false) {
        AppOverlay.showToast('登录错误请重新登录！');
      }
      AppRouter.pop();
      return true;
    } catch (e) {
      return false;
    }
  }
}
