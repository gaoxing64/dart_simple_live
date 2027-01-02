import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/modules/follow_user/follow_app_setting/follow_app_settings_controller.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/settings/settings_action.dart';
import 'package:simple_live_app/modules/follow_user/follow_user_controller.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';
import 'package:simple_live_app/widgets/settings/settings_menu.dart';
import 'package:simple_live_app/widgets/settings/settings_menu_check.dart';
import 'package:simple_live_app/widgets/settings/settings_number.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';
import 'package:simple_live_app/widgets/settings/settings_switch.dart';

class FollowSettingsPage extends GetView<FollowAppSettingsController> {
  const FollowSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PrismPageScaffold(
      title: "关注设置",
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          BottomPadding.of(context, minimum: 20),
        ),
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SettingsSectionHeader("分组管理", topPadding: 8),
              SettingsCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SettingsAction(
                      title: "分组管理",
                      onTap: controller.showTagsManager,
                    ),
                    AppStyle.divider,
                    // 按平台分类：主开关 + 展开的平台子开关。
                    // 平台标签是**动态筛选**（不写 Hive 分组），所以开启时顺手
                    // 清理旧「智能分组」留下的同名分组，避免第二栏两套入口。
                    Obx(
                      () => SettingsSwitch(
                        value: controller.appC.followGroupBySite.value,
                        title: "按平台分类",
                        subtitle: "在关注页第二栏显示平台标签，动态筛选、不新建分组",
                        onChanged: (e) {
                          controller.appC.setFollowGroupBySite(e);
                          if (e) {
                            controller.cleanupPlatformNamedTags();
                          } else {
                            // 主开关关掉 → 平台标签整批消失，挂着的平台
                            // 筛选要跟着清（分组筛选不受影响）
                            controller.clearSiteFilters();
                          }
                        },
                      ),
                    ),
                    Obx(() {
                      if (!controller.appC.followGroupBySite.value) {
                        return const SizedBox.shrink();
                      }
                      final siteIds = controller.orderedFollowSiteIds;
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppStyle.divider,
                          for (final siteId in siteIds) ...[
                            _buildSiteGroupSwitch(siteId),
                            if (siteId != siteIds.last) AppStyle.divider,
                          ],
                        ],
                      );
                    }),
                    AppStyle.divider,
                    // 关注样式：紧凑行 / 卡片网格，全局生效（二选一直接走 Prism Dropdown）。
                    Obx(
                      () => SettingsMenu<bool>(
                        title: "关注样式",
                        value: controller.appC.followStyleNotGrid.value,
                        valueMap: FollowUserController.followStyleMap,
                        onChanged: controller.appC.setFollowStyleNotGrid,
                      ),
                    ),
                  ],
                ),
              ),
              const SettingsSectionHeader("关注清理功能"),
              SettingsCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // todo：筛选条件设置
                    // SettingsAction(
                    //   title: "筛选条件设置",
                    // ),
                    SettingsMenuCheck<FollowUser>(
                      title: '选择要清理的用户',
                      subtitle: '默认条件为：观看时常低于30分钟，历史观看底部15',
                      confirmText: '清理',
                      itemToString: (user) => user.displayName, // 告诉组件如何显示用户名

                      // 这里传入您自己的筛选函数
                      itemsProvider: () async {
                        return controller.buildAutoCleanPool();
                      },
                      // 用户点击“清理”按钮后的回调
                      onConfirm: (List<FollowUser> selectedUsers) {
                        controller.cleanFollow(selectedUsers);
                      },
                    )
                  ],
                ),
              ),
              const SettingsSectionHeader("其他设置"),
              SettingsCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Obx(
                      () => SettingsSwitch(
                        value: controller.appC.hideOfflineFollow.value,
                        title: "隐藏离线关注",
                        onChanged: (e) {
                          controller.setFollowSetting(e);
                        },
                      ),
                    ),
                    Obx(
                      () => SettingsSwitch(
                        value: controller.appC.hideRemoveFollowButton.value,
                        title: "隐藏快速取关按钮",
                        onChanged: (e) {
                          controller.setRemoveFollowButton(e);
                        },
                      ),
                    ),
                    Obx(
                      () => SettingsSwitch(
                        value: controller.appC.followSnapshotEnable.value,
                        title: "直播状态快照",
                        subtitle: "恢复短时间内直播状态，降低风控风险",
                        onChanged: (e) {
                          controller.appC.setFollowSnapshotEnable(e);
                        },
                      ),
                    ),
                    AppStyle.divider,
                    Obx(
                      () => SettingsNumber(
                        value: controller.appC.dormancyThreshold.value,
                        title: "休眠阈值",
                        subtitle: "超过设定天数未观看的主播将被标记为休眠",
                        min: 0,
                        max: 42,
                        step: 1,
                        unit: "天",
                        displayValue: controller.appC.dormancyThreshold.value == 0
                            ? "关闭"
                            : "${controller.appC.dormancyThreshold.value}天",
                        onChanged: (e) {
                          controller.appC.setDormancyThreshold(e);
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SettingsSectionHeader("自动更新设置"),
              SettingsCard(
                child: Column(
                  children: [
                    Obx(
                      () => SettingsSwitch(
                        value: controller.appC.autoUpdateFollowEnable.value,
                        title: "自动更新关注直播状态",
                        onChanged: (e) {
                          controller.appC.setAutoUpdateFollowEnable(e);
                          FollowService.instance.initTimer();
                        },
                      ),
                    ),
                    Obx(
                      () => Visibility(
                        visible: controller.appC.autoUpdateFollowEnable.value,
                        child: AppStyle.divider,
                      ),
                    ),
                    Obx(
                      () => Visibility(
                        visible: controller.appC.autoUpdateFollowEnable.value,
                        child: SettingsAction(
                          title: "自动更新间隔",
                          value:
                              "${controller.appC.autoUpdateFollowDuration.value ~/ 60}小时${controller.appC.autoUpdateFollowDuration.value % 60}分钟",
                          onTap: () {
                            setTimer(context);
                          },
                        ),
                      ),
                    ),
                    AppStyle.divider,
                    Obx(
                      () => SettingsNumber(
                        value: controller.appC.updateFollowThreadCount.value,
                        title: "更新线程数",
                        subtitle: "多线程可以能更快的完成加载，但可能会因为请求太频繁导致读取状态失败",
                        min: 1,
                        max: 12,
                        onChanged: (e) {
                          controller.appC.setUpdateFollowThreadCount(e);
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SettingsSectionHeader("关注导入导出"),
              fileImportAndExportBuild(),
              const SettingsSectionHeader("数据校准"),
              SettingsCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SettingsAction(
                      title: "数据校准",
                      subtitle: '关注以及分组数据错乱可以点击此功能进行校准，请勿重复点击',
                      onTap: controller.followDataCheck,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 单个平台的分类子开关（平台 logo + 名称 + 开关）。
  ///
  /// 平台 logo 用 Row 包在 `SettingsSwitch` 外：material_ui 的
  /// `SwitchListTile` 没有 `leading` 位（只有 `secondary`，在开关另一侧），
  /// 包一层既能摆 logo，又让子开关比主开关多缩进一级、读出层级。
  /// 开关本体仍走 `SettingsSwitch`：滑块 / 轨道的 M3 配色与主开关一致。
  Widget _buildSiteGroupSwitch(String siteId) {
    final site = Sites.allSites[siteId];
    if (site == null) {
      return const SizedBox.shrink();
    }
    return Obx(
      () => Row(
        children: [
          AppStyle.hGap16,
          Image.asset(site.logo, width: 24, height: 24),
          AppStyle.hGap12,
          Expanded(
            child: SettingsSwitch(
              value: controller.appC.followSiteGroupSites.contains(siteId),
              title: site.name,
              onChanged: (e) => controller.setFollowSiteGroup(siteId, e),
            ),
          ),
        ],
      ),
    );
  }

  Widget fileImportAndExportBuild() {
    return SettingsCard(
      child: Column(
        children: [
          SettingsAction(
            leading: const Icon(Remix.save_2_line),
            title: "导出文件",
            onTap: () => FollowService.instance.exportFile(),
          ),
          SettingsAction(
            leading: const Icon(Remix.folder_open_line),
            title: "导入文件",
            onTap: () => FollowService.instance.inputFile(),
          ),
          SettingsAction(
            leading: const Icon(Remix.text),
            title: "导出文本",
            onTap: () => FollowService.instance.exportText(),
          ),
          SettingsAction(
            leading: const Icon(Remix.file_text_line),
            title: "导入文本",
            onTap: () => FollowService.instance.inputText(),
          ),
        ],
      ),
    );
  }

  void setTimer(BuildContext context) async {
    final current = controller.appC.autoUpdateFollowDuration.value;
    final hourCtrl = TextEditingController(text: (current ~/ 60).toString());
    final minCtrl = TextEditingController(text: (current % 60).toString());
    final result = await showFloatingDialog<Duration>(
      context: context,
      child: Builder(
        builder: (dialogContext) => AlertDialog(
          title: "自动更新间隔",
          hasFields: true,
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text("取消"),
            ),
            TextButton(
              onPressed: () {
                final h = int.tryParse(hourCtrl.text.trim()) ?? 0;
                final m = int.tryParse(minCtrl.text.trim()) ?? 0;
                if (h < 0 || m < 0 || m > 59 || (h == 0 && m == 0)) {
                  AppOverlay.showToast("请输入有效的小时和分钟（分钟 0–59）");
                  return;
                }
                Navigator.of(dialogContext).pop(Duration(hours: h, minutes: m));
              },
              child: const Text("确定"),
            ),
          ],
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: hourCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(hintText: "小时"),
                ),
              ),
              AppStyle.hGap8,
              const Text("小时"),
              AppStyle.hGap12,
              Expanded(
                child: TextField(
                  controller: minCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(hintText: "分钟"),
                ),
              ),
              AppStyle.hGap8,
              const Text("分钟"),
            ],
          ),
        ),
      ),
    );
    hourCtrl.dispose();
    minCtrl.dispose();
    if (result == null || result.inMinutes <= 0) {
      return;
    }
    controller.appC.setAutoUpdateFollowDuration(result.inMinutes);
    FollowService.instance.initTimer();
  }
}
