import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:flutter/widgets.dart';
import 'support/prism_test_app.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/account.dart';
import 'package:simple_live_app/modules/mine/account/douyin/douyin_qr_backend.dart';
import 'package:simple_live_app/modules/mine/account/douyin/douyin_qr_login_controller.dart';
import 'package:simple_live_app/modules/mine/account/douyin/douyin_qr_login_page.dart';

const String _kSamplePngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

class _StubBackend implements DouyinQrBackend {
  _StubBackend({required this.isEmbeddedInPage});

  @override
  final bool isEmbeddedInPage;

  @override
  Future<void> start({
    required DouyinQrLoginConfig config,
    required String interceptScript,
    required String entryUrl,
  }) async {}

  @override
  Future<void> reload({String? url}) async {}

  @override
  Future<void> setInteractive(bool interactive) async {}

  @override
  Future<List<DouyinQrCookie>> readCookies(DouyinQrLoginConfig config) async => const [];

  @override
  Future<void> navigateForCookies(String url) async {}

  @override
  Widget buildView(BuildContext context, {required bool interactive}) => const ColoredBox(
        key: ValueKey('embedded-webview'),
        color: Color(0xFF112233),
      );

  @override
  Future<void> dispose() async {}
}

class _StubProtocol implements DouyinQrProtocolAdapter {
  @override
  DouyinQrLoginConfig config() => const DouyinQrLoginConfig(
        entryUrl: 'https://creator.douyin.com/',
        fallbackEntryUrls: ['https://www.douyin.com/user/self'],
        cookieVerifyUrl: 'https://live.douyin.com/',
        cookieDomains: ['.douyin.com'],
        cookieUrls: ['https://live.douyin.com/'],
        loginCookieKeys: ['sessionid', 'sessionid_ss'],
        extraCookieKeys: ['ttwid'],
        getQrcodePath: '/passport/web/get_qrcode/',
        checkQrconnectPath: '/passport/web/check_qrconnect/',
        pollIntervalMs: 60000,
        rateLimitBackoffSecs: 10,
        verificationKeywords: ['安全验证'],
        verificationIframePatterns: ['captcha'],
        bridgeHandlerName: 'douyinQrEvent',
      );

  @override
  String buildInterceptScript() => '';

  @override
  DouyinQrLoginEvent parseEvent(String rawJson) => const DouyinQrLoginEvent(
        kind: DouyinQrLoginEventKind.waiting,
        message: '等待扫码',
      );

  @override
  DouyinQrMergedCookies mergeCookies(List<DouyinQrCookie> cookies) => const DouyinQrMergedCookies(
        hasLoginCookie: false,
        cookieHeader: '',
        credentialJson: '',
        presentKeys: [],
      );
}

class _StubLiveSite extends LiveSite {}

DouyinQrLoginController _createController({required bool embedded}) {
  final controller = DouyinQrLoginController(
    account: Account(
      id: '2',
      siteId: Constant.kDouyin,
      credential: '',
      isActive: false,
      createdAt: 0,
      updatedAt: 0,
      supportCookieLogin: true,
      supportQRLogin: true,
    ),
    site: Site(
      id: Constant.kDouyin,
      liveSite: _StubLiveSite(),
      logo: 'assets/images/douyin.png',
      name: '抖音直播',
      iconData: AppIcons.liveTv,
    ),
    protocol: _StubProtocol(),
    backendFactory: (_) => _StubBackend(isEmbeddedInPage: embedded),
  );
  Get.put<DouyinQrLoginController>(controller);
  return controller;
}

Widget _wrapPage() => wrapPrismTestApp(const DouyinQrLoginPage());

void main() {
  tearDown(() {
    Get.reset();
  });

  testWidgets('renders QR code, scanned badge, rate limit, expired, and error', (tester) async {
    final controller = _createController(embedded: true);
    await tester.pumpWidget(_wrapPage());
    await tester.pump();

    controller.qrcodeBytes.value = base64Decode(_kSamplePngBase64);
    controller.phase.value = DouyinQrPhase.waiting;
    controller.statusMessage.value = '请使用抖音 APP 扫描二维码登录';
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('遇到问题？打开官方登录页'), findsOneWidget);

    controller.phase.value = DouyinQrPhase.scanned;
    await tester.pump();
    expect(find.text('已扫描，待确认'), findsOneWidget);

    controller.phase.value = DouyinQrPhase.rateLimited;
    controller.backoffSeconds.value = 8;
    await tester.pump();
    expect(find.text('退避等待 8s'), findsOneWidget);

    controller.phase.value = DouyinQrPhase.expired;
    await tester.pump();
    expect(find.text('刷新二维码'), findsNWidgets(2));

    controller.phase.value = DouyinQrPhase.error;
    controller.statusMessage.value = '网络异常';
    await tester.pump();
    expect(find.text('切换备用入口'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);

    await Get.delete<DouyinQrLoginController>(force: true);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('shows embedded interactive toolbar on non-Linux platforms', (tester) async {
    final controller = _createController(embedded: true);
    await tester.pumpWidget(_wrapPage());
    await tester.pump();

    controller.phase.value = DouyinQrPhase.needsVerification;
    controller.isInteractive.value = true;
    await tester.pump();

    expect(find.byKey(const ValueKey('embedded-webview')), findsOneWidget);
    expect(find.text('已登录，保存'), findsOneWidget);
    expect(find.text('返回二维码'), findsOneWidget);

    await Get.delete<DouyinQrLoginController>(force: true);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('shows separate window controls on Linux non-embedded backend', (tester) async {
    final controller = _createController(embedded: false);
    await tester.pumpWidget(_wrapPage());
    await tester.pump();

    controller.phase.value = DouyinQrPhase.needsVerification;
    controller.isInteractive.value = true;
    await tester.pump();

    expect(find.text('独立验证窗口已打开'), findsOneWidget);
    expect(find.text('已登录，立即检测'), findsOneWidget);
    expect(find.text('重新打开验证窗口'), findsOneWidget);
    expect(find.text('返回二维码'), findsNWidgets(2));

    await Get.delete<DouyinQrLoginController>(force: true);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
