import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/modules/mine/account/bilibili/web_login_controller.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';

class BiliBiliWebLoginPage extends GetView<BiliBiliWebLoginController> {
  const BiliBiliWebLoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PrismPageScaffold(
      title: '哔哩哔哩账号登录',
      actions: [
        TextButton.icon(
          onPressed: controller.toQRLogin,
          icon: const Icon(AppIcons.qrCode, size: 18),
          label: const Text('二维码登录'),
        ),
      ],
      body: InAppWebView(
        onWebViewCreated: controller.onWebViewCreated,
        onLoadStop: controller.onLoadStop,
        initialSettings: InAppWebViewSettings(
          userAgent:
              'Mozilla/5.0 (iPhone; CPU iPhone OS 13_2_3 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/13.0.3 Mobile/15E148 Safari/604.1 Edg/118.0.0.0',
          useShouldOverrideUrlLoading: true,
        ),
        shouldOverrideUrlLoading: (webController, navigationAction) async {
          final uri = navigationAction.request.url;
          if (uri == null) {
            return NavigationActionPolicy.ALLOW;
          }
          if (uri.host == 'm.bilibili.com' || uri.host == 'www.bilibili.com') {
            await controller.logined();
            return NavigationActionPolicy.CANCEL;
          }
          return NavigationActionPolicy.ALLOW;
        },
      ),
    );
  }
}
