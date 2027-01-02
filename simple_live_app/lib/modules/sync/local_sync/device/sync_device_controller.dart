import 'dart:convert';

import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/controller/base_controller.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';
import 'package:simple_live_app/models/sync_client_info_model.dart';
import 'package:simple_live_app/requests/sync_client_request.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/platform_service.dart';
import 'package:simple_live_app/services/sync_service.dart';

class SyncDeviceController extends BaseController {
  final SyncClinet client;
  final SyncClientInfoModel info;
  SyncDeviceController({required this.client, required this.info});
  SyncClientRequest request = SyncClientRequest();

  Future<bool> showOverlayDialog() async {
    return await Utils.showAlertDialog(
      "是否覆盖远端数据？",
      title: "数据覆盖",
      confirm: "覆盖",
      cancel: "不覆盖",
    );
  }

  void syncFollowAndTag() async {
    try {
      var overlay = await showOverlayDialog();
      AppOverlay.showLoading(msg: "同步中...");
      var users = DBService.instance.getFollowList();
      var tags = DBService.instance.getFollowTagList();
      var data = json.encode(users.map((e) => e.toJson()).toList());
      var dataT = json.encode(tags.map((e) => e.toJson()).toList());
      await request.syncFollow(client, data, overlay: overlay);
      await request.syncTag(client, dataT, overlay: overlay);
      AppOverlay.showToast("已同步关注列表和分组");
    } catch (e) {
      AppOverlay.showToast("同步失败: ${LogSanitizer.sanitizeError(e)}");
      Log.logPrint(LogSanitizer.sanitizeError(e));
    } finally {
      AppOverlay.dismissLoading();
    }
  }

  void syncHistory() async {
    try {
      var overlay = await showOverlayDialog();
      AppOverlay.showLoading(msg: "同步中...");
      var histores = DBService.instance.getHistories();
      var data = json.encode(histores.map((e) => e.toJson()).toList());
      await request.syncHistory(client, data, overlay: overlay);
      AppOverlay.showToast("已同步历史记录");
    } catch (e) {
      AppOverlay.showToast("同步失败: ${LogSanitizer.sanitizeError(e)}");
      Log.logPrint(LogSanitizer.sanitizeError(e));
    } finally {
      AppOverlay.dismissLoading();
    }
  }

  void syncBlockedWord() async {
    try {
      var overlay = await showOverlayDialog();
      AppOverlay.showLoading(msg: "同步中...");
      var shieldList = AppSettingsController.instance.shieldList;
      var data = json.encode(shieldList.toList());
      await request.syncBlockedWord(client, data, overlay: overlay);
      AppOverlay.showToast("已同步屏蔽词");
    } catch (e) {
      AppOverlay.showToast("同步失败: ${LogSanitizer.sanitizeError(e)}");
      Log.logPrint(LogSanitizer.sanitizeError(e));
    } finally {
      AppOverlay.dismissLoading();
    }
  }

  // 通用平台账号同步
  void syncAccount({required String siteId}) async {
    try {
      final account = PlatformService.instance.accountList.where((ac) => ac.siteId == siteId).firstOrNull;
      if (account == null || !PlatformService.hasConfiguredCookie(account.credential)) {
        AppOverlay.showToast("未登录$siteId");
        return;
      }
      final confirmed = await Utils.showAlertDialog(
        "局域网同步使用明文 HTTP 传输，请确认当前网络环境可信，且目标设备为你本人持有。",
        title: "发送 $siteId 账号凭证",
        confirm: "确认发送",
      );
      if (!confirmed) {
        return;
      }
      AppOverlay.showLoading(msg: "同步中...");
      await request.syncAccount(client, account);
      AppOverlay.showToast("已同步$siteId账号");
    } catch (e) {
      AppOverlay.showToast("同步失败: ${LogSanitizer.sanitizeError(e)}");
      Log.logPrint(LogSanitizer.sanitizeError(e));
    } finally {
      AppOverlay.dismissLoading();
    }
  }
}
