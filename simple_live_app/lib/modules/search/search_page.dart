import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/search/aggregate_search_view.dart';
import 'package:simple_live_app/modules/search/search_controller.dart';
import 'package:simple_live_app/modules/search/search_list_controller.dart';
import 'package:simple_live_app/modules/search/search_list_view.dart';
import 'package:simple_live_app/widgets/app_popup_menu_item.dart';
import 'package:simple_live_app/widgets/expressive_site_tab_bar.dart';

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
    final scheme = Theme.of(context).colorScheme;

    return Center(
      child: Material(
        type: MaterialType.transparency,
        child: PopupMenuButton<int>(
          tooltip: "选择搜索类型",
          position: PopupMenuPosition.under,
          offset: const Offset(0, 4),
          borderRadius: _kTriggerRadius,
          shape: const RoundedRectangleBorder(borderRadius: M3EShape.radiusLarge),
          onOpened: () => FocusManager.instance.primaryFocus?.unfocus(),
          onSelected: (next) {
            M3EHaptics.selection();
            onChanged(next);
          },
          itemBuilder: (context) => List.generate(
            _modeValues.length,
            (index) => AppPopupMenuItem<int>(
              value: _modeValues[index],
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_modeLabels[index]),
                  if (_modeValues[index] == value) ...[
                    AppStyle.hGap8,
                    Icon(Icons.check_rounded, size: 16, color: scheme.primary),
                  ],
                ],
              ),
            ),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: scheme.secondaryContainer,
              borderRadius: _kTriggerRadius,
            ),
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
      ),
    );
  }
}

class SearchPage extends GetView<AppSearchController> {
  const SearchPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final iconStyle = AppStyle.iconButtonStyle(scheme);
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
            child: Scaffold(
              appBar: AppBar(
                automaticallyImplyLeading: false,
                toolbarHeight: 64,
                titleSpacing: 12,
                title: TextField(
                  controller: controller.searchController,
                  autofocus: true,
                  autocorrect: false,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: "搜点什么吧",
                    filled: true,
                    fillColor: scheme.surfaceContainerHigh,
                    border: const OutlineInputBorder(
                      borderRadius: M3EShape.radiusFull,
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: const OutlineInputBorder(
                      borderRadius: M3EShape.radiusFull,
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: M3EShape.radiusFull,
                      borderSide: BorderSide(color: scheme.primary.withValues(alpha: 0.6), width: 1.5),
                    ),
                    contentPadding: AppStyle.edgeInsetsH12,
                    prefixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          style: iconStyle,
                          tooltip: "返回",
                          onPressed: Get.back,
                          icon: const Icon(Icons.arrow_back_rounded),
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
                      ],
                    ),
                    suffixIcon: IconButton(
                      style: iconStyle,
                      tooltip: "搜索",
                      onPressed: controller.doSearch,
                      icon: const Icon(Icons.search_rounded),
                    ),
                  ),
                  onSubmitted: (e) {
                    controller.doSearch();
                  },
                ),
                bottom: aggregateEnabled
                    ? null
                    : ExpressiveSiteTabBar(
                        controller: controller.tabController,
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
