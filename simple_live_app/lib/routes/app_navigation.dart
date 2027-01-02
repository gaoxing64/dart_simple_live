import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:livecore/livecore.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/prism/app_dialogs.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/account.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/models/sync_client_info_model.dart';
import 'package:simple_live_app/routes/live_room_route_args.dart';
import 'package:simple_live_app/routes/route_path.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/sync_service.dart';

/// APP 页面跳转封装（全部走 `AppRouter`）。
class AppNavigator {
  static void toCategoryDetail({
    required Site site,
    required LiveSubCategory category,
  }) {
    AppRouter.pushNamed(RoutePath.kCategoryDetail, arguments: [site, category]);
  }

  static void toLiveRoomDetail({
    required Site site,
    required String roomId,
    List<LiveRoomTarget> together = const [],
  }) async {
    if (site.id == Constant.kBiliBili && !_biliBiliLogined() && AppSettingsController.instance.bilibiliLoginTip.value) {
      final result = await AppDialogs.showAlert(
        '哔哩哔哩需要登录才能观看高清直播，是否前往登录？',
        title: '登录哔哩哔哩',
        actions: [
          TextButton(
            onPressed: () {
              AppSettingsController.instance.setBiliBiliLoginTip(false);
              AppRouter.pop(false);
            },
            child: const Text('不再提示'),
          ),
        ],
      );
      if (result == true) {
        await toBiliBiliLogin();
        if (!_biliBiliLogined()) {
          AppOverlay.showToast('未完成登录', level: BannerLevel.warning);
        }
      }
    }

    AppRouter.pushNamed(
      RoutePath.kLiveRoomDetail,
      arguments: LiveRoomRouteArgs(site: site, roomId: roomId, together: together),
    );
  }

  static bool _biliBiliLogined() {
    return DBService.instance.getAllAccounts().any(
          (account) => account.siteId == Constant.kBiliBili && account.isActive,
        );
  }

  static Future toQRCoreLogin({required Account account}) async {
    if (account.siteId == Constant.kDouyin) {
      await AppRouter.pushNamed(RoutePath.kDouyinQRLogin, arguments: account);
      return;
    }
    await AppRouter.pushNamed(RoutePath.kAccountQRLogin, arguments: account);
  }

  static Future toBiliBiliWebLogin({required Account account}) async {
    AppRouter.pushNamed(RoutePath.kBiliBiliWebLogin, arguments: account);
  }

  static Future toBiliBiliLogin() async {
    final accounts = DBService.instance.getAllAccounts().where((account) => account.siteId == Constant.kBiliBili);
    if (accounts.isEmpty) {
      AppOverlay.showToast('未找到哔哩哔哩账号', level: BannerLevel.warning);
      return;
    }
    final account = accounts.first;
    if (Platform.isAndroid || Platform.isIOS) {
      await AppRouter.pushNamed(RoutePath.kBiliBiliWebLogin, arguments: account);
    } else {
      await AppRouter.pushNamed(RoutePath.kAccountQRLogin, arguments: account);
    }
  }

  static Future toSyncDevice(
    SyncClinet client,
    SyncClientInfoModel info,
  ) async {
    await AppRouter.pushNamed(
      RoutePath.kLocalSyncDevice,
      arguments: {
        'client': client,
        'info': info,
      },
    );
  }

  static void toFollowInfo(FollowUser follow) {
    AppRouter.pushNamed(RoutePath.kFollowInfo, arguments: follow);
  }
}
