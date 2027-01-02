import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/settings/indexed_settings/indexed_settings_controller.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';
import 'package:simple_live_app/widgets/settings/settings_menu.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';
import 'package:simple_live_app/widgets/settings/settings_switch.dart';

class IndexedSettingsPage extends GetView<IndexedSettingsController> {
  const IndexedSettingsPage({super.key});

  static String get _reorderHint => "拖动右侧图标排序";

  @override
  Widget build(BuildContext context) {
    return PrismPageScaffold(
      title: "主页设置",
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          BottomPadding.of(context, minimum: 20),
        ),
        children: [
          const SettingsSectionHeader("搜索", topPadding: 8),
          SettingsCard(
            child: Obx(
              () => SettingsSwitch(
                value: AppSettingsController.instance.aggregateSearchEnabled.value,
                title: "聚合搜索",
                subtitle: "开启后一次搜索所有支持平台，关闭后按平台搜索",
                onChanged: AppSettingsController.instance.setAggregateSearchEnabled,
              ),
            ),
          ),
          const SettingsSectionHeader("顶/底栏收起"),
          SettingsCard(
            child: Obx(
              () {
                var settings = AppSettingsController.instance;
                var anyOn = settings.hideTopBar.value || settings.hideBottomBar.value;
                return Column(
                  children: [
                    SettingsSwitch(
                      value: settings.hideTopBar.value,
                      title: "首页顶栏收起",
                      subtitle: "首页列表滑动时，收起顶栏",
                      onChanged: (e) {
                        settings.setHideTopBar(e);
                      },
                    ),
                    AppStyle.divider,
                    SettingsSwitch(
                      value: settings.hideBottomBar.value,
                      title: "首页底栏收起",
                      subtitle: "首页列表滑动时，收起底栏",
                      onChanged: (e) {
                        settings.setHideBottomBar(e);
                      },
                    ),
                    if (anyOn) ...[
                      AppStyle.divider,
                      SettingsMenu<int>(
                        title: "顶/底栏收起类型",
                        value: settings.barHideType.value,
                        valueMap: const {0: "即时", 1: "同步"},
                        onChanged: (e) {
                          settings.setBarHideType(e);
                        },
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
          SettingsSectionHeader("主页排序 ($_reorderHint，重启后生效)"),
          SettingsCard(
            child: Obx(
              () => ReorderableList(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: controller.homeSort.length,
                proxyDecorator: (child, index, animation) => child,
                onReorder: (oldIndex, newIndex) {
                  final adjusted = newIndex > oldIndex ? newIndex - 1 : newIndex;
                  controller.updateHomeSort(oldIndex, adjusted);
                },
                itemBuilder: (context, index) {
                  final key = controller.homeSort[index];
                  final e = Constant.allHomePages[key]!;
                  return ListRow(
                    key: ValueKey(e.title),
                    title: Text(e.title),
                    leading: Icon(e.iconData),
                    trailing: ReorderDragStartListener(
                      index: index,
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(AppIcons.dragHandleRounded),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          SettingsSectionHeader("平台排序 ($_reorderHint，重启后生效)"),
          SettingsCard(
            child: Obx(
              () => ReorderableList(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: controller.siteSort.length,
                proxyDecorator: (child, index, animation) => child,
                onReorder: (oldIndex, newIndex) {
                  final adjusted = newIndex > oldIndex ? newIndex - 1 : newIndex;
                  controller.updateSiteSort(oldIndex, adjusted);
                },
                itemBuilder: (context, index) {
                  final key = controller.siteSort[index];
                  final e = Sites.allSites[key]!;
                  return ListRow(
                    key: ValueKey(e.id),
                    title: Text(e.name),
                    leading: Image.asset(
                      e.logo,
                      width: 24,
                      height: 24,
                    ),
                    trailing: ReorderDragStartListener(
                      index: index,
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(AppIcons.dragHandleRounded),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
