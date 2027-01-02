import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/prism/app_dialogs.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/models/db/account.dart';
import 'package:simple_live_app/routes/app_navigation.dart';
import 'package:simple_live_app/services/platform_service.dart';

class AccountController extends GetxController {
  // refactor: widget-> util.showBottomSheet()-> decide args/qr/web
  // widget_detail: onTap()->login->out / onTap()->noLogin->util.showBottomSheet()
  //
  var accountList = PlatformService.instance.accountList;
  late Account curAccount;
  late Site site;

  void tap(Account ac) async {
    curAccount = ac;
    site = Sites.allSites[curAccount.siteId]!;
    if (ac.isActive) {
      var result = await Utils.showAlertDialog("确定要退出${site.name}账号吗？", title: "退出登录");
      if (result) {
        await PlatformService.instance.accountLogout(ac);
      }
    } else {
      login(ac);
    }
  }

  void login(Account account) {
    Utils.showBottomSheet(
      title: "登录${site.name}",
      child: Builder(
        builder: (sheetContext) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (account.supportWebLogin)
              PressSurface(
                fill: AppPalette.transparent,
                shape: AppShape.none,
                onPressed: () {
                  AppRouter.pop();
                  AppNavigator.toBiliBiliWebLogin(account: account);
                },
                child: const ListRow(
                  leading: Icon(AppIcons.accountCircleOutlined),
                  title: Text("Web登录"),
                  subtitle: Text("填写用户名密码登录"),
                  trailing: GlyphIcon(Glyphs.chevronForward, size: 16),
                ),
              ),
            if (account.supportQRLogin)
              PressSurface(
                fill: AppPalette.transparent,
                shape: AppShape.none,
                onPressed: () {
                  AppRouter.pop();
                  AppNavigator.toQRCoreLogin(account: curAccount);
                },
                child: ListRow(
                  leading: const Icon(AppIcons.qrCode),
                  title: const Text("扫码登录"),
                  subtitle: Text("使用${site.name}APP扫描二维码登录"),
                  trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                ),
              ),
            PressSurface(
              fill: AppPalette.transparent,
              shape: AppShape.none,
              onPressed: () {
                AppRouter.pop();
                doLogin();
              },
              child: const ListRow(
                leading: Icon(AppIcons.editOutlined),
                title: Text("Cookie登录"),
                subtitle: Text("手动输入Cookie登录"),
                trailing: GlyphIcon(Glyphs.chevronForward, size: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void doLogin() async {
    final params = await AppDialogs.showEditTexts(
      [
        const PrismTextEditItem(
          value: '',
          label: 'cookie',
          hintText: 'dy_did=...; acf_did=...;etc',
          obscureText: true,
          allowToggleObscure: true,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          key: 'cookie',
        ),
        if (site.id == Constant.kDouyu) ...[
          const PrismTextEditItem(
            value: '',
            label: 'dy_did',
            hintText: '10000000000000000000000000001501',
            obscureText: true,
            allowToggleObscure: true,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            key: 'dy_did',
          ),
          const PrismTextEditItem(
            value: '',
            label: 'LTP0',
            hintText: '自动更新cookie',
            obscureText: true,
            allowToggleObscure: true,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            key: 'LTP0',
          ),
        ]
      ],
      title: '请输入${site.name}参数',
    );
    if (params == null || params.isEmpty) {
      return;
    }
    var res = await PlatformService.instance.accountLogin(curAccount.copyWith(credential: jsonEncode(params)));
    if (res) {
      AppHaptics.success();
      AppOverlay.showToast('${site.name}登录成功!');
    } else {
      AppHaptics.error();
      AppOverlay.showToast('${site.name}参数认证错误，请重新设置');
    }
  }
}
