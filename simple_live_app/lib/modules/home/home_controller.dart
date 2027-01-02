import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/tab_view.dart';
import 'package:simple_live_app/app/controller/base_controller.dart';
import 'package:simple_live_app/app/event_bus.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/home/home_list_controller.dart';
import 'package:simple_live_app/modules/indexed/indexed_controller.dart';
import 'package:simple_live_app/modules/search/search_list_controller.dart';

/// 首页 tab 下标对应的平台 id；下标越界时返回 null。
String? siteIdAtHomeTab(int tabIndex) {
  final sites = Sites.supportSites;
  if (tabIndex < 0 || tabIndex >= sites.length) {
    return null;
  }
  return sites[tabIndex].id;
}

class HomeController extends GetxController with GetSingleTickerProviderStateMixin {
  late TabController tabController;
  HomeController() {
    tabController = TabController(length: Sites.supportSites.length, vsync: this);
  }

  StreamSubscription<dynamic>? streamSubscription;

  /// 搜索栏是否处于页内展开态。
  final searchExpanded = false.obs;

  /// 已提交的搜索关键词；非空且处于展开态时内容区切换为搜索结果。
  final searchQuery = ''.obs;

  /// 搜索模式：0=房间，1=主播。
  final searchMode = 0.obs;

  /// 首页当前是否处于主导航可见 Tab（用于限定 PopScope 返回拦截范围）。
  final isPageActive = true.obs;

  final TextEditingController searchController = TextEditingController();
  final FocusNode searchFocusNode = FocusNode();

  int _lastObservedTabIndex = 0;

  /// 当前是否应当展示搜索结果而非推荐流。
  bool get isShowingSearchResults => searchExpanded.value && searchQuery.value.isNotEmpty;

  void setPageActive(bool value) => isPageActive.value = value;

  @override
  void onInit() {
    streamSubscription = EventBus.instance.listen(
      EventBus.kBottomNavigationBarClicked,
      (index) {
        if (index == 0) {
          refreshOrScrollTop();
        }
      },
    );
    for (var site in Sites.supportSites) {
      if (!Get.isRegistered<HomeListController>(tag: site.id)) {
        Get.put(HomeListController(site), tag: site.id);
      }
      if (!Get.isRegistered<SearchListController>(tag: site.id)) {
        Get.put(SearchListController(site), tag: site.id);
      }
    }
    _lastObservedTabIndex = tabController.index;
    tabController.addListener(_onTabChanged);

    super.onInit();
  }

  void _onTabChanged() {
    final current = tabController.index;
    if (current == _lastObservedTabIndex) {
      return;
    }
    _lastObservedTabIndex = current;
    if (isShowingSearchResults) {
      _ensureCurrentSiteSearched();
    }
  }

  void refreshOrScrollTop() {
    final siteId = siteIdAtHomeTab(tabController.index);
    if (siteId == null) {
      return;
    }
    if (isShowingSearchResults && Get.isRegistered<SearchListController>(tag: siteId)) {
      Get.find<SearchListController>(tag: siteId).scrollToTopOrRefresh();
      return;
    }
    if (Get.isRegistered<HomeListController>(tag: siteId)) {
      BasePageController controller = Get.find<HomeListController>(tag: siteId);
      controller.scrollToTopOrRefresh();
    }
  }

  /// 展开首页页内搜索胶囊；若顶栏被滚动收起则先复位展开。
  void openSearch() {
    if (Get.isRegistered<IndexedController>()) {
      Get.find<IndexedController>().resetBars();
    }
    searchExpanded.value = true;
  }

  /// 输入框内容变化（或点击内置 `clearField` 一键清除按钮）。
  ///
  /// 首页搜索按回车提交（不边输边发请求），但清空输入时立即撤回搜索结果
  /// 回到推荐流，同时保持搜索框展开与焦点便于继续输入新词。
  void onSearchTextChanged(String value) {
    if (value.trim().isEmpty) {
      if (searchQuery.value.isNotEmpty) {
        clearSearchResults();
      }
      if (searchExpanded.value) {
        searchFocusNode.requestFocus();
      }
    }
  }

  /// 提交搜索关键词并在当前选中平台上执行查询。
  void submitSearch() {
    final query = searchController.text.trim();
    if (query.isEmpty) {
      clearSearchResults();
      return;
    }
    searchFocusNode.unfocus();
    final mode = searchMode.value;
    final queryChanged = searchQuery.value != query;
    searchQuery.value = query;
    for (final site in Sites.supportSites) {
      if (!Get.isRegistered<SearchListController>(tag: site.id)) {
        continue;
      }
      final ctrl = Get.find<SearchListController>(tag: site.id);
      if (queryChanged || ctrl.keyword != query || ctrl.searchMode.value != mode) {
        ctrl.clear();
        ctrl.keyword = query;
        ctrl.searchMode.value = mode;
      }
    }
    _ensureCurrentSiteSearched(force: true);
  }

  /// 切换搜索类型（0=房间，1=主播）；若已有激活搜索词则立即刷新当前平台结果。
  void setSearchMode(int mode) {
    if (searchMode.value == mode) {
      return;
    }
    searchMode.value = mode;
    for (final site in Sites.supportSites) {
      if (!Get.isRegistered<SearchListController>(tag: site.id)) {
        continue;
      }
      final ctrl = Get.find<SearchListController>(tag: site.id);
      ctrl.searchMode.value = mode;
      ctrl.clear();
    }
    if (isShowingSearchResults) {
      _ensureCurrentSiteSearched(force: true);
    }
  }

  /// 仅清空已提交搜索词与缓存结果，不收起搜索栏。
  void clearSearchResults() {
    searchQuery.value = '';
    for (final site in Sites.supportSites) {
      if (!Get.isRegistered<SearchListController>(tag: site.id)) {
        continue;
      }
      final ctrl = Get.find<SearchListController>(tag: site.id);
      ctrl.keyword = '';
      ctrl.clear();
    }
  }

  /// 收起搜索栏、清空关键词与结果并归还焦点。
  void closeSearch() {
    if (!searchExpanded.value && searchQuery.value.isEmpty && searchController.text.isEmpty) {
      return;
    }
    searchExpanded.value = false;
    searchController.clear();
    clearSearchResults();
    searchFocusNode.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _ensureCurrentSiteSearched({bool force = false}) {
    final query = searchQuery.value.trim();
    if (query.isEmpty) {
      return;
    }
    final siteId = siteIdAtHomeTab(tabController.index);
    if (siteId == null || !Get.isRegistered<SearchListController>(tag: siteId)) {
      return;
    }
    final ctrl = Get.find<SearchListController>(tag: siteId);
    final mode = searchMode.value;
    final needsRefresh = force ||
        ctrl.keyword != query ||
        ctrl.searchMode.value != mode ||
        (ctrl.list.isEmpty && !ctrl.pageEmpty.value && !ctrl.pageLoadding.value && !ctrl.pageError.value);
    ctrl.keyword = query;
    ctrl.searchMode.value = mode;
    if (needsRefresh) {
      ctrl.refreshData();
    }
  }

  @override
  void onClose() {
    tabController.removeListener(_onTabChanged);
    streamSubscription?.cancel();
    searchController.dispose();
    searchFocusNode.dispose();
    tabController.dispose();
    super.onClose();
  }
}
