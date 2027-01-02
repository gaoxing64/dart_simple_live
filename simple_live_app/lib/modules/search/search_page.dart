import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/search/aggregate_search_view.dart';
import 'package:simple_live_app/modules/search/search_controller.dart';
import 'package:simple_live_app/modules/search/search_list_controller.dart';
import 'package:simple_live_app/modules/search/search_list_view.dart';
import 'package:simple_live_app/widgets/prism_site_tab_bar.dart';

class _SearchModeSelector extends StatelessWidget {
  static const BorderRadius _kTriggerRadius = BorderRadius.all(Radius.circular(20));
  static const List<int> _modeValues = [0, 1];
  static const List<String> _modeLabels = ["房间", "主播"];

  final int value;
  final ValueChanged<int> onChanged;

  const _SearchModeSelector({
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;

    return Center(
      child: PopupAnchor(
        bare: true,
        placement: PopupPlacement.overAnchorStart,
        targetBuilder: (open) => PressSurface(
          fill: scheme.secondaryContainer,
          shape: AppShape.full,
          onPressed: () {
            FocusManager.instance.primaryFocus?.unfocus();
            open();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _modeLabels[_modeValues.indexOf(value)],
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSecondaryContainer,
                  ),
                ),
                AppStyle.hGap4,
                Icon(
                  Remix.arrow_down_s_line,
                  size: 16,
                  color: scheme.onSecondaryContainer,
                ),
              ],
            ),
          ),
        ),
        popupBuilder: (_) => PopupMenu(
          items: [
            for (var i = 0; i < _modeValues.length; i++)
              PopupMenuItem(
                label: _modeLabels[i],
                checked: _modeValues[i] == value,
                onPressed: () {
                  AppHaptics.selection();
                  onChanged(_modeValues[i]);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class SearchPage extends GetView<AppSearchController> {
  const SearchPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final aggregateEnabled = AppSettingsController.instance.aggregateSearchEnabled.value;
      return AnimatedBuilder(
        animation: controller.tabController,
        builder: (context, _) {
          final ScrollController activeController = aggregateEnabled
              ? controller.aggregateController.scrollController
              : Get.find<SearchListController>(
                  tag: Sites.supportSites[controller.index].id,
                ).scrollController;
          return PrimaryScrollController(
            controller: activeController,
            child: PrismScaffold(
              bar: PreferredSize(
                preferredSize: Size.fromHeight(aggregateEnabled ? 60 : 104),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: 60,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: "返回",
                              onPressed: AppRouter.pop,
                              icon: const GlyphIcon(Glyphs.arrowBack, size: 20),
                            ),
                            Obx(
                              () => _SearchModeSelector(
                                value: aggregateEnabled
                                    ? controller.aggregateController.searchMode.value
                                    : controller.searchMode.value,
                                onChanged: controller.onSearchModeChanged,
                              ),
                            ),
                            AppStyle.hGap8,
                            Expanded(
                              child: SearchField(
                                controller: controller.searchController,
                                autofocus: true,
                                hintText: "搜点什么吧",
                                onSubmitted: controller.doSearch,
                                trailing: ValueListenableBuilder<TextEditingValue>(
                                  valueListenable: controller.searchController,
                                  builder: (_, value, __) => value.text.isEmpty
                                      ? const SizedBox.shrink()
                                      : IconButton(
                                          tooltip: "清除",
                                          onPressed: () => controller.searchController.clear(),
                                          icon: const Icon(AppIcons.close, size: 16),
                                        ),
                                ),
                              ),
                            ),
                            AppStyle.hGap4,
                            IconButton(
                              tooltip: "搜索",
                              onPressed: controller.doSearch,
                              icon: const GlyphIcon(Glyphs.search, size: 20),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!aggregateEnabled)
                      PrismSiteTabBar(
                        controller: controller.tabController,
                      ),
                  ],
                ),
              ),
              body: PrimaryScrollController.none(
                child: aggregateEnabled
                    ? const AggregateSearchView()
                    : TabBarView(
                        controller: controller.tabController,
                        children: Sites.supportSites
                            .map((e) => SearchListView(
                                  e.id,
                                ))
                            .toList(),
                      ),
              ),
            ),
          );
        },
      );
    });
  }
}
