import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/home/home_controller.dart';
import 'package:simple_live_app/modules/home/home_list_controller.dart';
import 'package:simple_live_app/modules/home/home_list_view.dart';
import 'package:simple_live_app/modules/indexed/indexed_controller.dart';
import 'package:simple_live_app/modules/search/search_list_controller.dart';
import 'package:simple_live_app/modules/search/search_list_view.dart';
import 'package:simple_live_app/widgets/collapsible_top_bar_scaffold.dart';
import 'package:simple_live_app/widgets/keep_alive_wrapper.dart';
import 'package:simple_live_app/widgets/prism_expanding_search_bar.dart';
import 'package:simple_live_app/widgets/prism_site_tab_bar.dart';

class HomePage extends GetView<HomeController> {
  const HomePage({super.key});

  /// 宽屏阈值：大于等于该宽度时，平台纯 Logo 胶囊与展开的搜索框同排展示；
  /// 窄屏（移动端）展开搜索时顶栏全宽展示搜索框，紧凑平台 Logo 条滑出到下方。
  static const double _kWideSearchBreakpoint = 560.0;

  @override
  Widget build(BuildContext context) {
    final page = AnimatedBuilder(
      animation: controller.tabController,
      builder: (context, _) {
        return Obx(() {
          final expanded = controller.searchExpanded.value;
          final showingSearch = controller.isShowingSearchResults;
          final sites = Sites.supportSites;
          final int index = controller.tabController.index;
          final String? siteId = (index >= 0 && index < sites.length) ? sites[index].id : null;
          ScrollController? activeScrollController;
          if (siteId != null) {
            if (showingSearch && Get.isRegistered<SearchListController>(tag: siteId)) {
              activeScrollController = Get.find<SearchListController>(tag: siteId).scrollController;
            } else if (Get.isRegistered<HomeListController>(tag: siteId)) {
              activeScrollController = Get.find<HomeListController>(tag: siteId).scrollController;
            }
          }

          return LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.hasBoundedWidth && constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : MediaQuery.sizeOf(context).width;
              final isWide = width >= _kWideSearchBreakpoint;

              final scaffold = CollapsibleTopBarScaffold(
                appBar: _buildAppBar(context, width: width, isWide: isWide),
                body: _buildBody(isWide: isWide, expanded: expanded),
                collapseSource: Get.find<IndexedController>(),
              );
              if (activeScrollController == null) {
                return scaffold;
              }
              return PrimaryScrollController(
                controller: activeScrollController,
                child: scaffold,
              );
            },
          );
        });
      },
    );

    return Obx(() {
      final intercept = controller.isPageActive.value && controller.searchExpanded.value;
      return PopScope(
        key: const ValueKey('home-back-scope'),
        canPop: !intercept,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && controller.searchExpanded.value) {
            controller.closeSearch();
          }
        },
        child: page,
      );
    });
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context, {
    required double width,
    required bool isWide,
  }) {
    final scheme = context.colorScheme;
    final topPadding = MediaQuery.paddingOf(context).top;
    final bg = SurfaceLevel.page.colorOf(scheme);
    final innerWidth = math.max(160.0, width - 16.0);
    final sitesCount = Sites.supportSites.length;
    final compactTabsWidth = sitesCount * 38.0 + math.max(0, sitesCount - 1) * 4.0 + 16.0;
    final wideSearchMaxWidth = (innerWidth - compactTabsWidth - 8.0).clamp(240.0, 440.0);

    return PreferredSize(
      preferredSize: const Size.fromHeight(56),
      child: ColoredBox(
        color: bg,
        child: Padding(
          padding: EdgeInsets.only(top: topPadding),
          child: SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Obx(() {
                final expanded = controller.searchExpanded.value;
                final mode = controller.searchMode.value;
                final searchBar = PrismExpandingSearchBar(
                  expanded: expanded,
                  controller: controller.searchController,
                  focusNode: controller.searchFocusNode,
                  fieldKey: const Key('home-search-field'),
                  hintText: mode == 0 ? '搜索直播间' : '搜索主播',
                  onOpen: controller.openSearch,
                  onClose: controller.closeSearch,
                  onChanged: controller.onSearchTextChanged,
                  onSubmitted: controller.submitSearch,
                  maxExpandedWidth: isWide ? wideSearchMaxWidth : null,
                  fieldTrailing: _HomeSearchModeSelector(
                    mode: mode,
                    onSelected: controller.setSearchMode,
                  ),
                );

                if (isWide) {
                  return Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: PrismSiteTabBar(
                            key: const ValueKey('home-site-tab-bar'),
                            controller: controller.tabController,
                            compact: expanded,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      searchBar,
                    ],
                  );
                }

                // 窄屏：折叠态显示完整平台名称胶囊 + 右侧 🔍；展开态搜索胶囊占满顶栏，
                // 同时紧凑纯 Logo 平台条滑出在正文顶部，实现先搜词再切平台。
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 48),
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                          opacity: expanded ? 0.0 : 1.0,
                          child: IgnorePointer(
                            ignoring: expanded,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: PrismSiteTabBar(
                                key: const ValueKey('home-site-tab-bar'),
                                controller: controller.tabController,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(child: searchBar),
                  ],
                );
              }),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody({
    required bool isWide,
    required bool expanded,
  }) {
    final tabView = TabBarView(
      controller: controller.tabController,
      children: Sites.supportSites.map((e) => _HomeSiteTabPane(siteId: e.id)).toList(),
    );
    return Column(
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Easing.emphasizedDecelerate,
          alignment: Alignment.topCenter,
          child: (!isWide && expanded)
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Center(
                    child: PrismSiteTabBar(
                      key: const ValueKey('home-compact-site-bar'),
                      controller: controller.tabController,
                      height: 40,
                      compact: true,
                    ),
                  ),
                )
              : const SizedBox(width: double.infinity, height: 0),
        ),
        Expanded(child: tabView),
      ],
    );
  }
}

/// 单个平台 Tab 下的内容槽：常态展示推荐流，搜索生效时切到该平台搜索结果并保活推荐流位置。
class _HomeSiteTabPane extends GetView<HomeController> {
  const _HomeSiteTabPane({required this.siteId});

  final String siteId;

  @override
  Widget build(BuildContext context) {
    return KeepAliveWrapper(
      child: Obx(() {
        final showingSearch = controller.isShowingSearchResults;
        return IndexedStack(
          index: showingSearch ? 1 : 0,
          children: [
            HomeListView(siteId),
            if (showingSearch) SearchListView(siteId) else const SizedBox.shrink(),
          ],
        );
      }),
    );
  }
}

/// 首页搜索框内置「房间 / 主播」模式切换小胶囊（位于 `SearchField` 清除按钮之前）。
class _HomeSearchModeSelector extends StatelessWidget {
  const _HomeSearchModeSelector({
    required this.mode,
    required this.onSelected,
  });

  final int mode;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final label = mode == 0 ? '房间' : '主播';
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: PopupAnchor(
        bare: true,
        placement: PopupPlacement.overAnchorEnd,
        targetBuilder: (open) => Tooltip(
          message: '切换搜索类型',
          child: PressSurface(
            key: const Key('home-search-mode-button'),
            fill: scheme.secondaryContainer.withValues(alpha: 0.72),
            shape: AppShape.full,
            onPressed: () {
              AppHaptics.selection();
              open();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: AppTextStyle.caption1.of(context, emphasized: true).copyWith(
                          color: scheme.onSecondaryContainer,
                        ),
                  ),
                  const SizedBox(width: 2),
                  GlyphIcon(
                    Glyphs.chevronDown,
                    size: 12,
                    color: scheme.onSecondaryContainer,
                  ),
                ],
              ),
            ),
          ),
        ),
        popupBuilder: (_) => PopupMenu(
          items: [
            PopupMenuItem(
              label: '房间',
              checked: mode == 0,
              onPressed: () => onSelected(0),
            ),
            PopupMenuItem(
              label: '主播',
              checked: mode == 1,
              onPressed: () => onSelected(1),
            ),
          ],
        ),
      ),
    );
  }
}
