import 'dart:async';
import 'dart:convert';

import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/event_bus.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';
import 'package:simple_live_app/models/db/account.dart';
import 'package:simple_live_app/modules/mine/account/bilibili/web_login_controller.dart';
import 'package:simple_live_app/requests/common_request.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/live_room_prefetch.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/services/secure_vault_service.dart';

class PlatformService extends GetxService {
  static PlatformService get instance => Get.find<PlatformService>();

  /// 斗鱼游客态默认 `dy_did`（与 `livecore` 中 `DEFAULT_DY_DID` 保持一致）。
  static const String defaultDouyuDyDid = "10000000000000000000000000001501";

  /// 构造用于清空站点句柄内存凭证的 attrs JSON。
  ///
  /// `livecore` 绑定层与 Rust 侧都会跳过空串 `""`，因此退出登录时必须显式传入
  /// `{"cookie":""}`（斗鱼同时重置 `dy_did` 与 `LTP0`）。
  static String buildClearedAttrs(String siteId) {
    final attrs = <String, dynamic>{'cookie': ''};
    if (siteId == Constant.kDouyu) {
      attrs['dy_did'] = defaultDouyuDyDid;
      attrs['LTP0'] = '';
    }
    return jsonEncode(attrs);
  }

  StreamSubscription<dynamic>? subscription;

  RxList<Account> accountList = RxList();

  void _initAccount() {
    final vault = SecureVaultService.maybeInstance;
    accountList.value = DBService.instance.getAllAccounts().map((account) {
      final storedCredential = vault?.getAccountCredential(account.id) ?? account.credential;
      var hydrated = account.copyWith(credential: storedCredential);
      // 同一版本周期内不跳 DB 版本号，这里幂等补齐存量抖音账号的扫码登录能力标记。
      if (hydrated.siteId == Constant.kDouyin && !hydrated.supportQRLogin) {
        hydrated = hydrated.copyWith(supportQRLogin: true);
        unawaited(DBService.instance.addAccount(hydrated));
      }
      return hydrated;
    }).toList();
    // 自动更新
    for (var account in accountList) {
      accountLogin(account);
    }
  }

  // 更新指定的站点账户数据：内存保留凭证，明文 accountBox 仅写元数据，凭证单独落加密库。
  Future<void> updateAccount(Account ac) async {
    accountList.assignAll(
      accountList.map((a) => a.id == ac.id ? ac : a).toList(),
    );
    accountList.refresh();
    await SecureVaultService.maybeInstance?.setAccountCredential(ac.id, ac.credential);
    await DBService.instance.addAccount(ac);
  }

  Future<void> accountLogout(Account ac) async {
    var logout = ac.copyWith(
      id: ac.id,
      userName: '',
      avatar: '',
      uid: '',
      credential: '',
      isActive: false,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await updateAccount(logout);
    await SecureVaultService.maybeInstance?.deleteAccountCredential(ac.id);
    final site = Sites.allSites[ac.siteId];
    site?.liveSite.setSiteAttrs(buildClearedAttrs(ac.siteId));
    LiveRoomPrefetch.invalidateSite(ac.siteId);
    unawaited(BiliBiliWebLoginController.clearSiteWebCookies(ac.siteId));
  }

  Future<bool> accountLogin(Account ac) async {
    var site = Sites.allSites[ac.siteId]!;
    AccountInfo info = await site.liveSite.getAccountInfo(credential: ac.credential);
    // core 在校验失败时可能回传空 credential，不能拿它覆盖用户已保存的凭证 ——
    // 一次偶发失败就会把登录态从账号库里抹掉，之后每次开机都判失效。
    var credential = info.credential.isNotEmpty ? info.credential : ac.credential;
    var resAc = ac.copyWith(
      userName: info.name,
      avatar: info.avatar,
      uid: info.uid,
      credential: credential,
      isActive: info.isValid,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await updateAccount(resAc);
    if (hasConfiguredCookie(resAc.credential)) {
      site.liveSite.setSiteAttrs(resAc.credential);
    } else {
      site.liveSite.setSiteAttrs(buildClearedAttrs(ac.siteId));
    }
    LiveRoomPrefetch.invalidateSite(ac.siteId);
    // 从未登录（空 credential / 空 cookie）不是「失效」，不弹提示；
    // 只有配了凭证却校验不过才需要用户重新设置。
    if (!info.isValid && hasConfiguredCookie(ac.credential)) {
      SmartDialog.showToast('${site.name}账号失效，请重新设置');
    }
    return info.isValid;
  }

  /// credential 里有没有可校验的 cookie。
  static bool hasConfiguredCookie(String credential) {
    if (credential.trim().isEmpty) {
      return false;
    }
    try {
      var decoded = jsonDecode(credential);
      if (decoded is Map) {
        var cookie = decoded['cookie'];
        return cookie is String && cookie.isNotEmpty;
      }
    } catch (_) {
      // 非 JSON 的老格式按已配置处理
    }
    return true;
  }

  // ==================== 抖音 ====================

  final _douyinSite = Sites.allSites[Constant.kDouyin]!.liveSite;
  void _updateDouyinAttr() {
    var douyinHlsFirst = LocalStorageService.instance.getValue(LocalStorageService.kDouyinHlsFirst, false);
    Map<String, dynamic> params = {
      'hlsFirst': douyinHlsFirst,
    };
    _douyinSite.setSiteAttrs(jsonEncode(params));
  }

  // ==================== 虎牙 ====================

  static const String defaultHuyaSdkUa = "HYSDK(Windows,30000002)_APP(pc_exe&7090000&official)_SDK(trans&2.35.0.5996)";
  final _huyaSite = Sites.allSites[Constant.kHuya]!.liveSite;
  var huyaSdkUa = "".obs;

  void _initHuya() {
    huyaSdkUa.value = LocalStorageService.instance.getValue(LocalStorageService.kHuyaSdkUa, "");
    _updateHuyaAttr();
  }

  void _updateHuyaAttr() {
    var ua = huyaSdkUa.value.isNotEmpty ? huyaSdkUa.value : defaultHuyaSdkUa;
    _huyaSite.setSiteAttrs(jsonEncode(
      {
        'ua': ua,
      },
    ));
    Log.i("HuyaSite.HYSDK_UA 已设置: $ua");
  }

  Future<void> fetchHuyaSdkUa() async {
    try {
      SmartDialog.showLoading(msg: "正在拉取配置...");
      var request = CommonRequest();
      var config = await request.fetchHuyaConfig();
      var ua = config['hysdk_ua'] as String? ?? "";
      if (ua.isEmpty) {
        SmartDialog.dismiss();
        SmartDialog.showToast("配置中未找到 hysdk_ua");
        return;
      }
      huyaSdkUa.value = ua;
      await LocalStorageService.instance.setValue(LocalStorageService.kHuyaSdkUa, ua);
      _updateHuyaAttr();
      SmartDialog.dismiss();
      SmartDialog.showToast("虎牙配置已更新");
      Log.i("HuyaSite.HYSDK_UA 已更新: $ua");
    } catch (e) {
      SmartDialog.dismiss();
      SmartDialog.showToast("拉取配置失败: ${LogSanitizer.sanitizeError(e)}");
      Log.e("拉取虎牙配置失败: ${LogSanitizer.sanitizeError(e)}", StackTrace.current);
    }
  }

  // ==================== 生命周期 ====================

  @override
  void onInit() {
    subscription = EventBus.instance.listen(Constant.kUpdateAccount, (account) {
      if (account is Account) {
        Log.i('update Account (${account.siteId})');
        accountLogin(account);
      } else {
        // WebDAV 等批量恢复事件（只携带通知信号）：从加密库重新水合内存列表。
        _initAccount();
      }
    });
    _initAccount();
    _updateDouyinAttr();
    _initHuya();
    super.onInit();
  }

  @override
  void onClose() {
    subscription?.cancel();
  }
}
