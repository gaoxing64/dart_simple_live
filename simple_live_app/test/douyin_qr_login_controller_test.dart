import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/account.dart';
import 'package:simple_live_app/modules/mine/account/douyin/douyin_qr_backend.dart';
import 'package:simple_live_app/modules/mine/account/douyin/douyin_qr_login_controller.dart';

/// 1x1 透明 PNG base64，供二维码图片解码与渲染测试使用。
const String _kSamplePngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

class _FakeBackend implements DouyinQrBackend {
  _FakeBackend(this.callbacks, {this.isEmbeddedInPage = true});

  final DouyinQrBackendCallbacks callbacks;
  @override
  final bool isEmbeddedInPage;

  int startCount = 0;
  int reloadCount = 0;
  int disposeCount = 0;
  final List<bool> interactiveChanges = [];
  final List<String> navigatedUrls = [];
  List<DouyinQrCookie> cookiesToReturn = const [];
  List<DouyinQrCookie>? cookiesAfterNavigate;

  @override
  Future<void> start({
    required DouyinQrLoginConfig config,
    required String interceptScript,
    required String entryUrl,
  }) async {
    startCount += 1;
  }

  @override
  Future<void> reload({String? url}) async {
    reloadCount += 1;
  }

  @override
  Future<void> setInteractive(bool interactive) async {
    interactiveChanges.add(interactive);
  }

  @override
  Future<List<DouyinQrCookie>> readCookies(DouyinQrLoginConfig config) async {
    return cookiesToReturn;
  }

  @override
  Future<void> navigateForCookies(String url) async {
    navigatedUrls.add(url);
    if (cookiesAfterNavigate != null) {
      cookiesToReturn = cookiesAfterNavigate!;
    }
  }

  @override
  Widget buildView(BuildContext context, {required bool interactive}) => const SizedBox.shrink();

  @override
  Future<void> dispose() async {
    disposeCount += 1;
  }
}

class _FakeProtocolAdapter implements DouyinQrProtocolAdapter {
  final Map<String, DouyinQrLoginEvent> events = {};

  @override
  DouyinQrLoginConfig config() => const DouyinQrLoginConfig(
        entryUrl: 'https://creator.douyin.com/',
        fallbackEntryUrls: [
          'https://www.douyin.com/login_page?service=https%3A%2F%2Flive.douyin.com',
        ],
        cookieVerifyUrl: 'https://live.douyin.com/',
        cookieDomains: [
          '.douyin.com',
          'live.douyin.com',
          'www.douyin.com',
          'login.douyin.com',
        ],
        cookieUrls: ['https://live.douyin.com/'],
        loginCookieKeys: ['sessionid', 'sessionid_ss'],
        extraCookieKeys: ['ttwid'],
        getQrcodePath: '/passport/web/get_qrcode/',
        checkQrconnectPath: '/passport/web/check_qrconnect/',
        pollIntervalMs: 60000,
        rateLimitBackoffSecs: 2,
        verificationKeywords: ['安全验证'],
        verificationIframePatterns: ['captcha'],
        bridgeHandlerName: 'douyinQrEvent',
      );

  @override
  String buildInterceptScript() => '// test script';

  @override
  DouyinQrLoginEvent parseEvent(String rawJson) {
    return events[rawJson] ??
        const DouyinQrLoginEvent(
          kind: DouyinQrLoginEventKind.waiting,
          message: '等待扫码',
        );
  }

  @override
  DouyinQrMergedCookies mergeCookies(List<DouyinQrCookie> cookies) {
    final map = <String, String>{};
    for (final c in cookies) {
      if (c.value.isNotEmpty && c.value.toLowerCase() != 'deleted') {
        map[c.name] = c.value;
      }
    }
    final hasLogin = map.containsKey('sessionid') || map.containsKey('sessionid_ss');
    final header = map.entries.map((e) => '${e.key}=${e.value}').join('; ');
    return DouyinQrMergedCookies(
      hasLoginCookie: hasLogin,
      cookieHeader: header,
      credentialJson: hasLogin ? jsonEncode({'cookie': header}) : '',
      presentKeys: map.keys.toList()..sort(),
    );
  }
}

class _FakeLiveSite extends LiveSite {
  AccountInfo accountInfoToReturn = AccountInfo(
    name: '测试主播',
    avatar: 'https://example.com/a.png',
    uid: '10086',
    credential: '{"cookie":"sessionid=ok"}',
    isValid: true,
  );
  int getAccountInfoCalls = 0;

  @override
  Future<AccountInfo> getAccountInfo({required String credential}) async {
    getAccountInfoCalls += 1;
    return accountInfoToReturn;
  }
}

Account _sampleAccount() => Account(
      id: '2',
      siteId: Constant.kDouyin,
      credential: '{"cookie":"old=keep"}',
      isActive: false,
      createdAt: 0,
      updatedAt: 0,
      supportCookieLogin: true,
      supportQRLogin: true,
    );

Site _sampleSite(_FakeLiveSite liveSite) => Site(
      id: Constant.kDouyin,
      liveSite: liveSite,
      logo: 'assets/images/douyin.png',
      name: '抖音直播',
      iconData: Icons.live_tv,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    Get.reset();
  });

  test('model toString redacts secrets', () {
    final poll = QRPollResult(
      status: QRStatus.scanned,
      credential: '{"cookie":"sessionid=TOP_SECRET_VALUE"}',
      message: 'ok',
    );
    expect(poll.toString(), isNot(contains('TOP_SECRET_VALUE')));
    expect(poll.toString(), contains('<redacted>'));

    const cookie = DouyinQrCookie(
      name: 'sessionid',
      value: 'TOP_SECRET_COOKIE',
      domain: '.douyin.com',
    );
    expect(cookie.toString(), isNot(contains('TOP_SECRET_COOKIE')));
    expect(cookie.toString(), contains('<redacted>'));

    const merged = DouyinQrMergedCookies(
      hasLoginCookie: true,
      cookieHeader: 'sessionid=TOP_SECRET_COOKIE',
      credentialJson: '{"cookie":"sessionid=TOP_SECRET_COOKIE"}',
      presentKeys: ['sessionid'],
    );
    expect(merged.toString(), isNot(contains('TOP_SECRET_COOKIE')));
    expect(merged.toString(), contains('presentKeys'));
  });

  test('full QR login flow navigates for cookies when needed and saves once', () async {
    final protocol = _FakeProtocolAdapter()
      ..events['qr'] = const DouyinQrLoginEvent(
        kind: DouyinQrLoginEventKind.qrCode,
        qrcodeBase64: _kSamplePngBase64,
        qrcodeIndexUrl: 'https://sso.douyin.com/qr',
        message: '请扫码',
      )
      ..events['scanned'] = const DouyinQrLoginEvent(
        kind: DouyinQrLoginEventKind.scanned,
        message: '已扫描',
      )
      ..events['confirmed'] = const DouyinQrLoginEvent(
        kind: DouyinQrLoginEventKind.confirmed,
        redirectUrl: 'https://live.douyin.com/',
        message: '已确认',
      );

    late _FakeBackend backend;
    final liveSite = _FakeLiveSite();
    final saved = <Account>[];
    var closedCount = 0;

    final controller = DouyinQrLoginController(
      account: _sampleAccount(),
      site: _sampleSite(liveSite),
      protocol: protocol,
      backendFactory: (cb) {
        backend = _FakeBackend(cb, isEmbeddedInPage: false);
        backend.cookiesToReturn = const [];
        backend.cookiesAfterNavigate = const [
          DouyinQrCookie(
            name: 'sessionid',
            value: 'valid_token',
            domain: '.douyin.com',
          ),
        ];
        return backend;
      },
      persistAccount: (ac, _) async => saved.add(ac),
      showToast: (_) {},
      onSuccessClose: () => closedCount += 1,
    );

    controller.onInit();
    await Future<void>.delayed(Duration.zero);
    expect(controller.phase.value, DouyinQrPhase.loading);

    controller.handleRawEvent('qr');
    expect(controller.phase.value, DouyinQrPhase.waiting);
    expect(controller.qrcodeBytes.value, isNotNull);

    controller.handleRawEvent('scanned');
    expect(controller.phase.value, DouyinQrPhase.scanned);

    // 连续上报两次 confirmed，验证防重入只落盘一次。
    controller.handleRawEvent('confirmed');
    controller.handleRawEvent('confirmed');
    await Future<void>.delayed(const Duration(milliseconds: 950));

    expect(backend.navigatedUrls, ['https://live.douyin.com/']);
    expect(liveSite.getAccountInfoCalls, 1);
    expect(saved.length, 1);
    expect(saved.first.isActive, isTrue);
    expect(saved.first.userName, '测试主播');
    expect(controller.phase.value, DouyinQrPhase.success);
    expect(closedCount, 1);

    controller.onClose();
    expect(backend.disposeCount, 1);
  });

  test('error_code=7 enters rateLimited backoff without rotating QR code', () async {
    final protocol = _FakeProtocolAdapter()
      ..events['qr'] = const DouyinQrLoginEvent(
        kind: DouyinQrLoginEventKind.qrCode,
        qrcodeBase64: _kSamplePngBase64,
        message: '请扫码',
      )
      ..events['qr_new'] = const DouyinQrLoginEvent(
        kind: DouyinQrLoginEventKind.qrCode,
        qrcodeIndexUrl: 'https://sso.douyin.com/other',
        message: '新码',
      )
      ..events['limit'] = const DouyinQrLoginEvent(
        kind: DouyinQrLoginEventKind.rateLimited,
        errorCode: 7,
        retryAfterSecs: 2,
        message: '限流退避',
      );

    late _FakeBackend backend;
    final controller = DouyinQrLoginController(
      account: _sampleAccount(),
      site: _sampleSite(_FakeLiveSite()),
      protocol: protocol,
      backendFactory: (cb) => backend = _FakeBackend(cb),
    );
    controller.onInit();
    await Future<void>.delayed(Duration.zero);

    controller.handleRawEvent('qr');
    final originalBytes = controller.qrcodeBytes.value;
    controller.handleRawEvent('limit');

    expect(controller.phase.value, DouyinQrPhase.rateLimited);
    // 退避期间手动 refresh 与新二维码事件均不得覆盖现有二维码。
    await controller.refreshQrCode();
    controller.handleRawEvent('qr_new');
    expect(backend.reloadCount, 0);
    expect(controller.qrcodeBytes.value, same(originalBytes));
    expect(controller.qrcodeIndexUrl.value, isEmpty);

    controller.onClose();
  });

  test('error_code=2046 switches backend to interactive verification mode', () async {
    final protocol = _FakeProtocolAdapter()
      ..events['verify'] = const DouyinQrLoginEvent(
        kind: DouyinQrLoginEventKind.needsVerification,
        errorCode: 2046,
        message: '需要二次验证',
      );

    late _FakeBackend backend;
    final controller = DouyinQrLoginController(
      account: _sampleAccount(),
      site: _sampleSite(_FakeLiveSite()),
      protocol: protocol,
      backendFactory: (cb) => backend = _FakeBackend(cb),
    );
    controller.onInit();
    await Future<void>.delayed(Duration.zero);

    controller.handleRawEvent('verify');
    await Future<void>.delayed(Duration.zero);

    expect(controller.phase.value, DouyinQrPhase.needsVerification);
    expect(controller.isInteractive.value, isTrue);
    expect(backend.interactiveChanges, [true]);

    controller.onClose();
  });

  test('invalid getAccountInfo does NOT overwrite existing account', () async {
    final protocol = _FakeProtocolAdapter();
    final liveSite = _FakeLiveSite()
      ..accountInfoToReturn = AccountInfo(
        credential: '{"cookie":"bad"}',
        isValid: false,
      );
    final saved = <Account>[];
    late _FakeBackend backend;

    final controller = DouyinQrLoginController(
      account: _sampleAccount(),
      site: _sampleSite(liveSite),
      protocol: protocol,
      backendFactory: (cb) {
        backend = _FakeBackend(cb);
        backend.cookiesToReturn = const [
          DouyinQrCookie(
            name: 'sessionid',
            value: 'expired_token',
            domain: '.douyin.com',
          ),
        ];
        return backend;
      },
      persistAccount: (ac, _) async => saved.add(ac),
    );
    controller.onInit();
    await Future<void>.delayed(Duration.zero);

    await controller.checkCookiesNow();
    expect(liveSite.getAccountInfoCalls, 1);
    expect(saved, isEmpty);
    expect(controller.phase.value, DouyinQrPhase.needsVerification);
    expect(controller.isInteractive.value, isTrue);

    controller.onClose();
  });
}
