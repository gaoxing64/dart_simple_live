import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/modules/mine/account/account_controller.dart';
import 'package:simple_live_app/services/platform_service.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/settings/m3e_segmented_group.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';
import 'package:simple_live_app/widgets/site_setting_card.dart';

class AccountPage extends GetView<AccountController> {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return PrismPageScaffold(
      title: '平台配置',
      body: Obx(
        () => ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            12,
            16,
            BottomPadding.of(context, minimum: 20),
          ),
          children: [
            DecoratedBox(
              decoration: ShapeDecoration(
                color: scheme.secondaryContainer.withValues(alpha: 0.65),
                shape: AppShape.all(AppCorner.listGroup),
              ),
              child: Padding(
                padding: AppStyle.edgeInsetsA16,
                child: Row(
                  children: [
                    Icon(
                      Remix.information_line,
                      size: 20,
                      color: scheme.onSecondaryContainer,
                    ),
                    AppStyle.hGap12,
                    Expanded(
                      child: Text(
                        '哔哩哔哩账号/斗鱼需要登录才能看高清晰度的直播，其他平台暂无此限制。',
                        style: AppTextStyle.caption1.of(context).copyWith(
                              color: scheme.onSecondaryContainer,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SettingsSectionHeader('账号登录', topPadding: 20),
            M3ESegmentedGroup(
              children: [
                for (final acItem in controller.accountList)
                  SiteSettingCard(
                    acItem,
                    onTap: () => controller.tap(acItem),
                  ),
              ],
            ),
            const SettingsSectionHeader('接口配置', topPadding: 20),
            M3ESegmentedGroup(
              children: [
                Obx(
                  () {
                    final hasUa = PlatformService.instance.huyaSdkUa.value.isNotEmpty;
                    return PressSurface(
                      fill: AppPalette.transparent,
                      shape: AppShape.none,
                      onPressed: () async {
                        final result = await Utils.showAlertDialog(
                          '是否从网络拉取虎牙最新配置？',
                          title: '拉取虎牙配置',
                        );
                        if (result) {
                          await PlatformService.instance.fetchHuyaSdkUa();
                        }
                      },
                      child: ListRow(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        leading: Image.asset(
                          'assets/images/huya.png',
                          width: 36,
                          height: 36,
                        ),
                        title: const Text('虎牙直播'),
                        subtitle: Text(
                          hasUa ? '已自定义 HYSDK_UA' : '点击拉取最新配置',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                        trailing: GlyphIcon(
                          Glyphs.chevronForward,
                          size: 16,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
