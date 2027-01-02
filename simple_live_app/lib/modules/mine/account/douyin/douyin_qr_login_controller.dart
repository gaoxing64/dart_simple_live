import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/account.dart';
import 'package:simple_live_app/services/live_room_prefetch.dart';
import 'package:simple_live_app/services/platform_service.dart';

import 'douyin_qr_backend.dart';

/// 抖音扫码登录页面状态机阶段。
enum DouyinQrPhase {
  loading,
  waiting,
  scanned,
  confirmed,
  verifying,
  success,
  expired,
  rateLimited,
  needsVerification,
  error,
}

/// 协议门面抽象，默认委托至 `RustDouyinQrProtocol`（便于单元测试注入 Fake）。
abstract class DouyinQrProtocolAdapter {
  DouyinQrLoginConfig config();
  String buildInterceptScript();
  DouyinQrLoginEvent parseEvent(String rawJson);
  DouyinQrMergedCookies mergeCookies(List<DouyinQrCookie> cookies);
}

class RustDouyinQrProtocolAdapter implements DouyinQrProtocolAdapter {
  const RustDouyinQrProtocolAdapter();

  @override
  DouyinQrLoginConfig config() => RustDouyinQrProtocol.config();

  @override
  String buildInterceptScript() => RustDouyinQrProtocol.buildInterceptScript();

  @override
  DouyinQrLoginEvent parseEvent(String rawJson) => RustDouyinQrProtocol.parseEvent(rawJson);

  @override
  DouyinQrMergedCookies mergeCookies(List<DouyinQrCookie> cookies) => RustDouyinQrProtocol.mergeCookies(cookies);
}

/// 跨五端统一的抖音扫码登录控制器。
///
/// 安全约束：
/// - 绝不打印 Cookie、二维码 base64、token 或完整 `Account` 对象；
/// - 仅在 `getAccountInfo` 返回 `isValid == true` 后才写入账号库与站点句柄，
///   避免一次失败覆盖用户已有登录态。
class DouyinQrLoginController extends GetxController {
  DouyinQrLoginController({
    Account? account,
    Site? site,
    DouyinQrProtocolAdapter protocol = const RustDouyinQrProtocolAdapter(),
    DouyinQrBackendFactory? backendFactory,
    Future<void> Function(Account account, Site site)? persistAccount,
    void Function(String message)? showToast,
    void Function()? onSuccessClose,
  })  : _injectedAccount = account,
        _injectedSite = site,
        _protocol = protocol,
        _backendFactory = backendFactory ?? createDouyinQrBackend,
        _persistAccount = persistAccount,
        _showToast = showToast,
        _onSuccessClose = onSuccessClose;

  final Account? _injectedAccount;
  final Site? _injectedSite;
  final DouyinQrProtocolAdapter _protocol;
  final DouyinQrBackendFactory _backendFactory;
  final Future<void> Function(Account account, Site site)? _persistAccount;
  final void Function(String message)? _showToast;
  final void Function()? _onSuccessClose;

  late final Account account;
  late final Site site;
  late final DouyinQrLoginConfig config;
  late final DouyinQrBackend backend;

  final Rx<DouyinQrPhase> phase = DouyinQrPhase.loading.obs;
  final RxString statusMessage = '正在连接抖音官方登录页…'.obs;
  final Rxn<Uint8List> qrcodeBytes = Rxn<Uint8List>();
  final RxString qrcodeIndexUrl = ''.obs;
  final RxInt remainingSeconds = 0.obs;
  final RxInt backoffSeconds = 0.obs;
  final RxBool isInteractive = false.obs;
  final RxBool isPageLoading = true.obs;
  final RxString errorMessage = ''.obs;
  final RxInt entryIndex = 0.obs;

  Timer? _pollTimer;
  Timer? _countdownTimer;
  Timer? _backoffTimer;
  Timer? _loadTimeoutTimer;

  DouyinQrPhase _phaseBeforeBackoff = DouyinQrPhase.waiting;
  bool _isFinalizing = false;
  bool _isExtractingCookies = false;
  bool _disposed = false;
  String? _lastRedirectUrl;

  bool get isEmbeddedInPage => backend.isEmbeddedInPage;

  List<String> get _allEntryUrls => <String>[
        config.entryUrl,
        ...config.fallbackEntryUrls,
      ];

  String get currentEntryUrl => _allEntryUrls[entryIndex.value % _allEntryUrls.length];

  @override
  void onInit() {
    super.onInit();
    account = _injectedAccount ?? AppRouter.currentArguments as Account;
    site = _injectedSite ?? Sites.allSites[account.siteId]!;
    config = _protocol.config();
    backend = _backendFactory(
      DouyinQrBackendCallbacks(
        onRawEvent: handleRawEvent,
        onError: _handleBackendError,
        onInteractiveWindowClosed: _handleInteractiveWindowClosed,
        onLoadingChanged: (loading) => isPageLoading.value = loading,
      ),
    );
    unawaited(startSession());
  }

  /// 初始化或重置整个登录会话（清理旧 Cookie 并加载官方登录页）。
  Future<void> startSession({bool keepEntryIndex = true}) async {
    if (_disposed) return;
    _cancelTimers();
    _isFinalizing = false;
    _isExtractingCookies = false;
    _lastRedirectUrl = null;
    if (!keepEntryIndex) {
      entryIndex.value = 0;
    }
    errorMessage.value = '';
    qrcodeBytes.value = null;
    qrcodeIndexUrl.value = '';
    remainingSeconds.value = 0;
    backoffSeconds.value = 0;
    isInteractive.value = false;
    phase.value = DouyinQrPhase.loading;
    statusMessage.value = '正在连接抖音官方登录页…';

    await backend.start(
      config: config,
      interceptScript: _protocol.buildInterceptScript(),
      entryUrl: currentEntryUrl,
    );
    if (_disposed) return;
    _startTimers();
  }

  /// 刷新当前二维码（限流退避期间忽略自动刷新，保护当前二维码）。
  Future<void> refreshQrCode() async {
    if (_disposed) return;
    if (phase.value == DouyinQrPhase.rateLimited) {
      return;
    }
    _cancelLoadTimeout();
    errorMessage.value = '';
    qrcodeBytes.value = null;
    qrcodeIndexUrl.value = '';
    remainingSeconds.value = 0;
    phase.value = DouyinQrPhase.loading;
    statusMessage.value = '正在刷新二维码…';
    await backend.reload();
    _startLoadTimeout();
  }

  /// 切换到下一个备用官方登录入口并重新开始。
  Future<void> switchEntryUrl() async {
    entryIndex.value = (entryIndex.value + 1) % _allEntryUrls.length;
    await startSession(keepEntryIndex: true);
  }

  /// 切换至可交互官方登录页（内嵌浮层或 Linux 独立窗口）。
  Future<void> openOfficialVerification({String? reason}) async {
    if (_disposed) return;
    _cancelLoadTimeout();
    phase.value = DouyinQrPhase.needsVerification;
    if (reason != null && reason.isNotEmpty) {
      statusMessage.value = reason;
    } else {
      statusMessage.value = backend.isEmbeddedInPage ? '请在官方登录页完成验证，完成后将自动同步登录态' : '已在独立窗口打开官方验证页，完成验证后将自动登录';
    }
    isInteractive.value = true;
    await backend.setInteractive(true);
    _startPollTimer();
  }

  /// 从交互验证态返回二维码视图。
  Future<void> backToQrCode() async {
    if (_disposed) return;
    isInteractive.value = false;
    await backend.setInteractive(false);
    if (qrcodeBytes.value != null || qrcodeIndexUrl.value.isNotEmpty) {
      phase.value = DouyinQrPhase.waiting;
      statusMessage.value = '请使用抖音 APP 扫描二维码登录';
    } else {
      await refreshQrCode();
    }
  }

  /// 用户点击“已登录，保存/立即检测”时主动核验一次 Cookie。
  Future<void> checkCookiesNow({bool manual = false}) async {
    if (_disposed || _isFinalizing) return;
    final cookies = await backend.readCookies(config);
    if (_disposed) return;
    final merged = _protocol.mergeCookies(cookies);
    if (merged.hasLoginCookie) {
      await _finalizeLogin(merged);
      return;
    }
    if (manual) {
      _emitToast('尚未检测到有效登录状态，请先在官方页面完成登录');
    }
  }

  /// 处理 JS 拦截脚本上报的事件（仅记录脱敏状态，不打印原始载荷）。
  void handleRawEvent(String rawJson) {
    if (_disposed) return;
    DouyinQrLoginEvent event;
    try {
      event = _protocol.parseEvent(rawJson);
    } catch (_) {
      return;
    }
    _applyEvent(event);
  }

  void _applyEvent(DouyinQrLoginEvent event) {
    if (_isFinalizing || phase.value == DouyinQrPhase.success) {
      return;
    }

    switch (event.kind) {
      case DouyinQrLoginEventKind.qrCode:
        // 限流退避期间保持现有二维码不被误覆盖。
        if (phase.value == DouyinQrPhase.rateLimited &&
            (qrcodeBytes.value != null || qrcodeIndexUrl.value.isNotEmpty)) {
          return;
        }
        _cancelLoadTimeout();
        if (event.qrcodeBase64 != null && event.qrcodeBase64!.isNotEmpty) {
          try {
            qrcodeBytes.value = base64Decode(event.qrcodeBase64!);
          } catch (_) {
            qrcodeBytes.value = null;
          }
        }
        if (event.qrcodeIndexUrl != null && event.qrcodeIndexUrl!.isNotEmpty) {
          qrcodeIndexUrl.value = event.qrcodeIndexUrl!;
        }
        if (qrcodeBytes.value == null && qrcodeIndexUrl.value.isEmpty) {
          return;
        }
        if (!isInteractive.value) {
          phase.value = DouyinQrPhase.waiting;
        }
        statusMessage.value = event.message;
        _updateExpiryCountdown(event.expireAt);
        return;

      case DouyinQrLoginEventKind.waiting:
        if (!isInteractive.value &&
            phase.value != DouyinQrPhase.rateLimited &&
            (qrcodeBytes.value != null || qrcodeIndexUrl.value.isNotEmpty)) {
          phase.value = DouyinQrPhase.waiting;
          statusMessage.value = event.message;
        }
        return;

      case DouyinQrLoginEventKind.scanned:
        _cancelLoadTimeout();
        if (!isInteractive.value) {
          phase.value = DouyinQrPhase.scanned;
        }
        statusMessage.value = event.message;
        return;

      case DouyinQrLoginEventKind.confirmed:
        _cancelLoadTimeout();
        _cancelCountdown();
        _lastRedirectUrl = event.redirectUrl;
        phase.value = DouyinQrPhase.confirmed;
        statusMessage.value = event.message;
        unawaited(_confirmAndExtractCookies());
        return;

      case DouyinQrLoginEventKind.expired:
        _cancelLoadTimeout();
        _cancelCountdown();
        if (!isInteractive.value) {
          phase.value = DouyinQrPhase.expired;
        }
        statusMessage.value = event.message;
        return;

      case DouyinQrLoginEventKind.rateLimited:
        _cancelLoadTimeout();
        // 关键风控约束：error_code=7 时只退避倒计时，不轮换当前二维码。
        if (phase.value != DouyinQrPhase.rateLimited) {
          _phaseBeforeBackoff = phase.value;
        }
        phase.value = DouyinQrPhase.rateLimited;
        final secs = event.retryAfterSecs ?? config.rateLimitBackoffSecs;
        _startBackoffCountdown(secs, event.message);
        return;

      case DouyinQrLoginEventKind.needsVerification:
        unawaited(openOfficialVerification(reason: event.message));
        return;

      case DouyinQrLoginEventKind.error:
        _cancelLoadTimeout();
        if (!isInteractive.value) {
          phase.value = DouyinQrPhase.error;
          errorMessage.value = event.message;
          statusMessage.value = event.message;
        }
        return;
    }
  }

  Future<void> _confirmAndExtractCookies() async {
    if (_disposed || _isFinalizing || _isExtractingCookies) return;
    _isExtractingCookies = true;
    try {
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (_disposed || _isFinalizing) return;

      var merged = _protocol.mergeCookies(await backend.readCookies(config));
      if (!merged.hasLoginCookie) {
        // Linux webkit_webview 的 getAllCookies 仅返回当前 URI Cookie：确认后补导航一次。
        final verifyUrl = _lastRedirectUrl ?? config.cookieVerifyUrl;
        await backend.navigateForCookies(verifyUrl);
        if (_disposed || _isFinalizing) return;
        merged = _protocol.mergeCookies(await backend.readCookies(config));
      }

      if (merged.hasLoginCookie) {
        await _finalizeLogin(merged);
      } else {
        Log.w('抖音扫码已确认但未读到核心登录 Cookie，keys=${merged.presentKeys}');
        await openOfficialVerification(
          reason: '扫码已确认，请在官方登录页完成跳转后点击“已登录，保存”',
        );
      }
    } finally {
      _isExtractingCookies = false;
    }
  }

  Future<void> _finalizeLogin(DouyinQrMergedCookies merged) async {
    if (_disposed || _isFinalizing) return;
    _isFinalizing = true;
    _cancelCountdown();
    _cancelLoadTimeout();
    phase.value = DouyinQrPhase.verifying;
    statusMessage.value = '正在校验抖音账号信息…';

    try {
      final info = await site.liveSite.getAccountInfo(
        credential: merged.credentialJson,
      );
      if (_disposed) return;

      if (!info.isValid) {
        Log.w('抖音扫码 Cookie 校验未通过，keys=${merged.presentKeys}');
        _isFinalizing = false;
        await openOfficialVerification(
          reason: '会话校验未通过，请在官方登录页完成验证后重试',
        );
        return;
      }

      final credential = info.credential.isNotEmpty ? info.credential : merged.credentialJson;
      final resAc = account.copyWith(
        userName: info.name,
        avatar: info.avatar,
        uid: info.uid,
        credential: credential,
        isActive: true,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );

      final persist = _persistAccount;
      if (persist != null) {
        await persist(resAc, site);
      } else {
        await PlatformService.instance.updateAccount(resAc);
        site.liveSite.setSiteAttrs(resAc.credential);
        LiveRoomPrefetch.invalidateSite(site.id);
      }

      _cancelTimers();
      phase.value = DouyinQrPhase.success;
      statusMessage.value = '登录成功';
      await AppHaptics.success();
      _emitToast('${site.name}登录成功！');
      if (_onSuccessClose != null) {
        _onSuccessClose!();
      } else {
        AppRouter.pop(true);
      }
    } catch (e) {
      Log.w('抖音扫码账号校验失败: ${LogSanitizer.sanitizeError(e)}');
      if (_disposed) return;
      _isFinalizing = false;
      phase.value = DouyinQrPhase.error;
      errorMessage.value = '账号校验失败，请检查网络后重试（不会覆盖已有账号）';
      statusMessage.value = errorMessage.value;
    }
  }

  void _emitToast(String message) {
    final handler = _showToast;
    if (handler != null) {
      handler(message);
    } else {
      AppOverlay.showToast(message);
    }
  }

  void _handleBackendError(String message) {
    if (_disposed || phase.value == DouyinQrPhase.success) return;
    _cancelLoadTimeout();
    phase.value = DouyinQrPhase.error;
    errorMessage.value = message;
    statusMessage.value = message;
  }

  void _handleInteractiveWindowClosed() {
    if (_disposed || phase.value == DouyinQrPhase.success) return;
    isInteractive.value = false;
    unawaited(checkCookiesNow());
  }

  void _startTimers() {
    _startPollTimer();
    _startLoadTimeout();
  }

  void _startPollTimer() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(
      Duration(milliseconds: config.pollIntervalMs),
      (_) {
        if (_disposed || _isFinalizing) return;
        if (isInteractive.value || phase.value == DouyinQrPhase.confirmed) {
          unawaited(checkCookiesNow());
        }
      },
    );
  }

  void _startLoadTimeout() {
    _cancelLoadTimeout();
    _loadTimeoutTimer = Timer(const Duration(seconds: 18), () {
      if (_disposed || isInteractive.value) return;
      if (phase.value == DouyinQrPhase.loading && qrcodeBytes.value == null && qrcodeIndexUrl.value.isEmpty) {
        phase.value = DouyinQrPhase.error;
        errorMessage.value = '获取二维码超时，可切换备用入口或直接打开官方登录页。';
        statusMessage.value = errorMessage.value;
      }
    });
  }

  void _updateExpiryCountdown(int? expireAt) {
    _cancelCountdown();
    if (expireAt == null) {
      remainingSeconds.value = 0;
      return;
    }
    final nowSecs = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final initial = expireAt - nowSecs;
    if (initial <= 0) {
      remainingSeconds.value = 0;
      return;
    }
    remainingSeconds.value = initial;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_disposed ||
          phase.value == DouyinQrPhase.confirmed ||
          phase.value == DouyinQrPhase.verifying ||
          phase.value == DouyinQrPhase.success) {
        timer.cancel();
        return;
      }
      final next = remainingSeconds.value - 1;
      remainingSeconds.value = next > 0 ? next : 0;
      if (next <= 0) {
        timer.cancel();
        if (!isInteractive.value && phase.value != DouyinQrPhase.rateLimited) {
          phase.value = DouyinQrPhase.expired;
          statusMessage.value = '二维码已过期，请点击刷新';
        }
      }
    });
  }

  void _startBackoffCountdown(int seconds, String message) {
    _backoffTimer?.cancel();
    backoffSeconds.value = seconds > 0 ? seconds : config.rateLimitBackoffSecs;
    statusMessage.value = message;
    _backoffTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_disposed) {
        timer.cancel();
        return;
      }
      final next = backoffSeconds.value - 1;
      backoffSeconds.value = next > 0 ? next : 0;
      if (next <= 0) {
        timer.cancel();
        if (phase.value == DouyinQrPhase.rateLimited) {
          phase.value = _phaseBeforeBackoff == DouyinQrPhase.loading ? DouyinQrPhase.waiting : _phaseBeforeBackoff;
          statusMessage.value = phase.value == DouyinQrPhase.scanned ? '已扫描，请在抖音 APP 上确认登录' : '请使用抖音 APP 扫描二维码登录';
        }
      }
    });
  }

  void _cancelLoadTimeout() {
    _loadTimeoutTimer?.cancel();
    _loadTimeoutTimer = null;
  }

  void _cancelCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
  }

  void _cancelTimers() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _cancelCountdown();
    _backoffTimer?.cancel();
    _backoffTimer = null;
    _cancelLoadTimeout();
  }

  @override
  void onClose() {
    _disposed = true;
    _cancelTimers();
    unawaited(backend.dispose());
    super.onClose();
  }
}
