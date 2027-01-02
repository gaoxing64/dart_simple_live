import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/modules/follow_user/follow_tag_manager.dart';
import 'package:simple_live_app/modules/follow_user/follow_user_controller.dart';
import 'package:simple_live_app/modules/follow_user/widgets/follow_member_row.dart';
import 'package:simple_live_app/modules/follow_user/widgets/follow_sidebar.dart';
import 'package:simple_live_app/modules/indexed/indexed_controller.dart';
import 'package:simple_live_app/routes/app_navigation.dart';
import 'package:simple_live_app/routes/route_path.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/widgets/collapsible_top_bar_scaffold.dart';
import 'package:simple_live_app/widgets/keep_alive_wrapper.dart';
import 'package:simple_live_app/widgets/live_room_card.dart';
import 'package:simple_live_app/widgets/page_grid_view.dart';

class FollowUserPage extends GetView<FollowUserController> {
  const FollowUserPage({super.key});

  @override
  Widget build(BuildContext context) {
    final page = Obx(() {
      final ScrollController activeController = switch (controller.activeTab.value) {
        1 => controller.liveScrollController,
        2 => controller.offlineScrollController,
        _ => controller.scrollController,
      };

      return PrimaryScrollController(
        controller: activeController,
        child: CollapsibleTopBarScaffold(
          appBar: _buildAppBar(),
          collapseSource: Get.find<IndexedController>(),
          // 侧栏宽度由它自己的内容决定（见 [FollowSidebar]），列数不能在这层
          // 用「整窗宽 - 固定侧栏宽」算；把可用宽度传下去，由内容列在剩余空间
          // 里自己量（见 [_buildBody]）。
          body: LayoutBuilder(
            builder: (context, constraints) {
              final compact = FollowSidebar.isCompact(constraints.maxWidth);
              return _buildBody(context, constraints.maxWidth, compact);
            },
          ),
        ),
      );
    });
    // 搜索展开时，系统返回 / 鼠标侧键先收起搜索。
    // 必须同时限定关注页当前可见：本页被 KeepAlive 保活，切到别的 Tab 后仍
    // 在树上，无条件 PopScope 会吞掉其他 Tab 的返回操作。
    return Obx(() {
      final intercept = controller.isPageActive.value && controller.searchExpanded.value;
      return PopScope(
        key: const ValueKey('follow-back-scope'),
        canPop: !intercept,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && controller.searchExpanded.value) {
            controller.closeSearch();
          }
        },
        child: page,
      );
    });
  }

  /// 顶栏搜索展开/收起的时长与曲线。
  ///
  /// 三个槽位（leading / title / actions）共用同一份，展开才像「一个动作」
  /// 而不是三处各跳一下。曲线沿用本页折叠卡片与顶栏收起的口径。
  static const Duration _kSearchAnim = Duration(milliseconds: 280);
  static const Curve _kSearchIn = Curves.easeOutCubic;
  static const Curve _kSearchOut = Curves.easeInCubic;

  /// leading 状态槽的宽度。普通态只有刷新、选择态只有 ✕；
  /// 保留原两图标槽的视觉留白，切换时不位移。
  static const double _kLeadingSlotWidth = 96;

  /// leading 左侧留白。
  ///
  /// `leadingWidth` 放宽后 leading 内容整体贴左（不再被 `Center` 居中），只隔着
  /// 按钮自己那点内衬，横屏时几乎贴住左侧导航栏；补这一段回到 Material 惯例。
  static const double _kLeadingInset = 8;

  /// leading 里一个状态的外壳：**定宽** + 内容贴左，key 交给 `AnimatedSwitcher`。
  ///
  /// `AnimatedSwitcher` 内部那个 Stack 取最宽子项做尺寸、对齐写死居中：普通态
  /// 与选择态图标数不同（刷新 / ✕）。不统一宽度的话，过渡途中 Stack 仍按
  /// 槽宽布局，✕ 会被居中摆放，等过渡结束才跳回左端。
  Widget _leadingSlot(String key, Widget child) {
    return SizedBox(
      key: ValueKey(key),
      width: _kLeadingSlotWidth,
      child: Align(alignment: Alignment.centerLeft, child: child),
    );
  }

  /// 顶栏槽位的通用切换：淡入淡出 + 沿水平方向滑一小段（纯 transform，
  /// 不改布局，所以不会牵动顶栏高度）。
  Widget _fadeSlideSlot(Widget child, {double from = 0.12}) {
    return AnimatedSwitcher(
      duration: _kSearchAnim,
      switchInCurve: _kSearchIn,
      switchOutCurve: _kSearchOut,
      transitionBuilder: (inner, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          // 同一条动画驱动进出：入站时 from→0（从那一侧滑进来），
          // 出站时 0→from（往同一侧滑出去），整组像是被推让开的。
          position: Tween(begin: Offset(from, 0), end: Offset.zero).animate(animation),
          child: inner,
        ),
      ),
      child: child,
    );
  }

  /// 顶栏：标题 + 刷新按钮 + 搜索 + 排序 + 更多菜单（含分组管理）。
  ///
  /// 搜索是**图标 + 原位展开**：点右侧 🔍 后，title 槽位换成胶囊输入框（从右边缘
  /// 长出来）、右侧整排图标让位；胶囊的外观与交互照搬搜索页，返回键收在胶囊内部
  /// （见 [_buildSearchField]）—— 不再叠一个常驻的搜索行在 tab 上方，那一行平时
  /// 不提供任何信息，却常年吃掉一格高度。
  /// 顶栏高度必须恒等于 `preferredSize`（`CollapsibleTopBarScaffold` 拿它换算
  /// 收起比例），所以宽度过渡只发生在 title 槽位内部，整体高度一帧都不变。
  ///
  /// 有勾选时进入选择态（设计稿）：leading 变 ✕（清空选择）、标题变
  /// 「已选择 N 位」、排序按钮换成「编辑」主色胶囊；此时不给搜索入口。
  /// 分组管理入口按设计稿收进右侧 ⋮ 弹层，不再占一个独立图标；
  /// 刷新按钮只在普通态保留；搜索展开时返回键在胶囊内部，leading 整槽收起。
  /// 顶栏随滚动收起，顶栏不做玻璃/形变效果：底部 dock 的那套形变只服务
  /// 底栏自身（见 [NavigationDock]），套到会随滚动改变高度的 AppBar 上会打架。
  PreferredSizeWidget _buildAppBar() {
    return PreferredSize(
      preferredSize: const Size.fromHeight(56),
      child: Obx(() {
        final collapseLeading = controller.searchExpanded.value && controller.selectedIds.isEmpty;
        return _buildAppBarContent(collapseLeading);
      }),
    );
  }

  Widget _buildAppBarContent(bool collapseLeading) {
    return Builder(
      builder: (context) {
        final scheme = context.colorScheme;
        return SizedBox(
          height: 56,
          child: Row(
            children: [
              // leading 槽位
              if (!collapseLeading)
                Padding(
                  padding: const EdgeInsets.only(left: _kLeadingInset),
                  child: Obx(() {
                    final Widget slot;
                    if (controller.selectedIds.isNotEmpty) {
                      final close = IconButton(
                        key: const ValueKey('close'),
                        tooltip: "退出选择",
                        onPressed: controller.clearSelection,
                        icon: const GlyphIcon(Glyphs.close, size: 20),
                      );
                      slot = _leadingSlot('close', close);
                    } else {
                      final icons = Row(
                        key: const ValueKey('normal'),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _fadeSlideSlot(
                            FollowService.instance.updating.value
                                ? const IconButton(
                                    key: ValueKey('refreshing'),
                                    tooltip: "刷新中",
                                    onPressed: null,
                                    icon: ActivityIndicator(size: 18),
                                  )
                                : IconButton(
                                    key: const ValueKey('refresh'),
                                    tooltip: "刷新",
                                    onPressed: () {
                                      AppHaptics.light();
                                      controller.refreshData();
                                    },
                                    icon: const Icon(AppIcons.refresh, size: 20),
                                  ),
                            from: -0.12,
                          ),
                        ],
                      );
                      slot = _leadingSlot('normal', icons);
                    }
                    return _fadeSlideSlot(slot, from: -0.12);
                  }),
                ),
              // title 槽位
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: collapseLeading ? 12 : 4),
                  child: Obx(
                    () => AnimatedSwitcher(
                      duration: _kSearchAnim,
                      switchInCurve: _kSearchIn,
                      switchOutCurve: _kSearchOut,
                      transitionBuilder: (inner, animation) => inner.key == const ValueKey('title')
                          ? FadeTransition(opacity: animation, child: inner)
                          : AnimatedBuilder(
                              animation: animation,
                              builder: (_, child) => ClipRRect(
                                borderRadius: AppStyle.radius24,
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  widthFactor: animation.value,
                                  child: child,
                                ),
                              ),
                              child: FadeTransition(opacity: animation, child: inner),
                            ),
                      child: controller.searchExpanded.value
                          ? _buildSearchField()
                          : Text(
                              key: const ValueKey('title'),
                              controller.selectedIds.isEmpty
                                  ? "关注用户"
                                  : "已选择 ${controller.selectedIds.length.humanizedCount(locale: 'zh_CN')} 位",
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.headline.of(context).copyWith(color: scheme.onSurface),
                            ),
                    ),
                  ),
                ),
              ),
              // actions 槽位
              Obx(() {
                final expanded = controller.searchExpanded.value;
                final selecting = controller.selectedIds.isNotEmpty;
                final actions = _fadeSlideSlot(
                  KeyedSubtree(
                    key: ValueKey('${expanded ? 'x' : 'c'}${selecting ? 's' : 'n'}'),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!expanded && !selecting)
                          IconButton(
                            tooltip: "搜索",
                            onPressed: controller.openSearch,
                            icon: const GlyphIcon(Glyphs.search, size: 20),
                          ),
                        if (!expanded)
                          (selecting
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: "移入分组",
                                      onPressed: controller.showQuickGroupDialog,
                                      icon: const Icon(Remix.folder_add_line, size: 20),
                                    ),
                                    IconButton(
                                      tooltip: "多开播放",
                                      onPressed: controller.openMultiPlayFromSelection,
                                      icon: const Icon(Remix.play_circle_line, size: 20),
                                    ),
                                  ],
                                )
                              : IconButton(
                                  tooltip: "排序方式",
                                  icon: const Icon(Remix.sort_asc, size: 20),
                                  onPressed: controller.showSortDialog,
                                )),
                        if (!expanded)
                          PopupAnchor(
                            bare: true,
                            placement: PopupPlacement.overAnchorEnd,
                            targetBuilder: (open) => IconButton(
                              tooltip: "更多",
                              onPressed: open,
                              icon: const Icon(AppIcons.moreVert, size: 20),
                            ),
                            popupBuilder: (_) => PopupMenu(
                              items: [
                                PopupMenuItem(
                                  label: "分组管理",
                                  onPressed: showFollowTagManagerSheet,
                                ),
                                PopupMenuItem(
                                  label: "模式切换",
                                  onPressed: controller.showFollowStyleDialog,
                                ),
                                PopupMenuItem(
                                  label: "赛事订阅",
                                  onPressed: () => AppOverlay.showToast("此功能暂未开放！敬请期待！"),
                                ),
                                PopupMenuItem(
                                  label: "关注设置",
                                  onPressed: () => AppRouter.pushNamed(RoutePath.kSettingsFollow),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                );
                return _SlotWidthCollapse(visible: !expanded, child: actions);
              }),
              const SizedBox(width: 4),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSearchField() {
    return Row(
      key: const Key('follow-search-field'),
      children: [
        IconButton(
          tooltip: "收起搜索",
          onPressed: controller.closeSearch,
          icon: const GlyphIcon(Glyphs.arrowBack, size: 20),
        ),
        AppStyle.hGap4,
        Expanded(
          child: SearchField(
            controller: controller.searchController,
            autofocus: true,
            hintText: "搜索关注的主播",
            onChanged: (v) => controller.searchQuery.value = v,
            trailing: ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller.searchController,
              builder: (_, value, __) => value.text.isEmpty
                  ? const SizedBox.shrink()
                  : IconButton(
                      tooltip: "清除",
                      onPressed: () {
                        controller.searchController.clear();
                        controller.searchQuery.value = "";
                      },
                      icon: const Icon(AppIcons.close, size: 16),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  /// 三栏布局的第二、三栏：竖排标签侧栏 + 内容列表。
  ///
  /// 侧栏**始终显示**：竖屏时底部导航栏占的是底部，左边只此一栏；宽度由
  /// 标签内容决定（[FollowSidebar] 自己量），长分组名到上限后省略截断。
  /// 内容列的列数必须在**扣掉侧栏后的剩余宽度**里算：`MediaQuery` 的整窗宽
  /// 会把侧栏占掉的那一截也算进去，宽窗口会少算一档。
  /// （第一栏是外壳的 NavigationRail / 底部导航，不归本页管。）
  Widget _buildBody(BuildContext context, double availableWidth, bool compact) {
    return Row(
      // 侧栏高度只占内容本身（不再是 Expanded 撑满），不 stretch 会被 Row
      // 按交叉轴居中，整栏浮在页面中段而不是从顶部往下排。
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Obx(
          () => FollowSidebar(
            availableWidth: availableWidth,
            compact: compact,
            items: controller.sidebarItems,
            selectedKey: controller.activeSidebarKey,
            onSelect: controller.selectSidebarItem,
          ),
        ),
        // 二级菜单与内容之间**不画分割线**：菜单项的强调线与留白已经够了，
        // 再插一根竖线反而把内容区切碎。
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              var count = width ~/ 500;
              if (count < 1) count = 1;
              // 卡片模式仍以 2 列为下限：手机竖屏一律两列，保证一屏能看
              // 足够多的直播间（1 列大卡实测太宽、效率低）。窄屏的宽度
              // 让给「紧凑侧栏」——它在两字模式下连计数一起收起。
              var c = width ~/ 200;
              if (c < 2) {
                c = 2;
              }
              return Obx(
                () {
                  final hide = AppSettingsController.instance.hideRemoveFollowButton.value;
                  final live = controller.liveSection;
                  final offline = controller.offlineSection;
                  // 本帧所有卡片 / 行共用同一份分组名映射。必须在这里（Obx
                  // 构建窗口内）读，分组增删改 / 调序后侧栏与内容一起重建。
                  final groupNames = controller.groupNamesByFollowId;
                  // 筛选态的空态判据：选中了某个平台 / 分组、但过滤后没有成员。
                  // 在 Obx 构建窗口内读 hasActiveFilter / filteredMembers（内部读
                  // groupedView → list / tagList / liveStatus），筛选失效回落、
                  // 搜索词变化都会自动重算。
                  final filterEmpty = controller.hasActiveFilter && controller.filteredMembers.isEmpty;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      // 三页 ViewPager：侧栏在左，翻页走**纵轴**（与首页壳
                      // 「侧边栏在左就垂直滑动」同一约定）。
                      // 手势不参与：每页都是竖向滚动列表，再让纵向手势翻页会
                      // 和列表抢同一根轴；切换入口只有左侧第二栏。
                      PageView(
                        controller: controller.pageController,
                        scrollDirection: Axis.vertical,
                        physics: const NeverScrollableScrollPhysics(),
                        children: [
                          KeepAliveWrapper(
                            child: _FilterFadeThrough(
                              filterKey: controller.activeSidebarKey,
                              child: PageGridView(
                                pageController: controller,
                                padding: AppStyle.edgeInsetsA12,
                                firstRefresh: true,
                                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                                mainAxisSpacing: 12,
                                crossAxisSpacing: 12,
                                sections: _buildGroupedSections(count, c, hide, groupNames),
                              ),
                            ),
                          ),
                          PageGridView(
                            pageController: controller,
                            padding: AppStyle.edgeInsetsA12,
                            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 12,
                            scrollOverride: controller.liveScrollController,
                            sections: _liveSections(live, count, c, hide, groupNames),
                          ),
                          PageGridView(
                            pageController: controller,
                            padding: AppStyle.edgeInsetsA12,
                            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 12,
                            scrollOverride: controller.offlineScrollController,
                            sections: _offlineSections(offline, count, c, hide, groupNames),
                          ),
                        ],
                      ),
                      // 搜索无结果提示必须叠在列表之上而不能取代 PageGridView，
                      // 否则内部的 EasyRefresh(refreshOnStart: true) 不会被构建，首次进入不会触发数据拉取。
                      // 同时排除加载中与列表本身为空的状态，避免刷新过程中闪现提示。
                      if ((filterEmpty || (live.isEmpty && offline.isEmpty)) &&
                          !controller.pageLoadding.value &&
                          controller.list.isNotEmpty &&
                          controller.searchQuery.value.trim().isNotEmpty)
                        const Center(child: Text("没有匹配的关注")),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  /// 「直播中」视图的段：卡片网格 / 紧凑行（随全局布局设置，见 [_liveSections]）。
  List<PageGridSection> _liveSections(
    List<FollowUser> live,
    int count,
    int c,
    bool hide,
    Map<String, List<String>> groupNames,
  ) {
    final cardMode = AppSettingsController.instance.followStyleNotGrid.value == false;
    return [
      GridSection(
        header: _SectionHeader(live: true, count: live.length),
        crossAxisCount: cardMode ? c : count,
        itemExtent: cardMode ? PageGridView.kDefaultItemExtent : FollowMemberRow.rowExtent,
        itemCount: live.length,
        mainAxisSpacing: cardMode ? 12 : 4,
        crossAxisSpacing: 12,
        itemBuilder: (_, i) {
          final u = live[i];
          final groups = groupNames[u.id] ?? const <String>[];
          if (cardMode) {
            return _buildLiveCard(u, groups);
          }
          // 紧凑行也要能看出在播：头像描边圈 + 直播标题
          // （FollowMemberRow 自己会按 liveStatus 切副标题）。
          return Obx(() {
            final selectionActive = controller.selectedIds.isNotEmpty;
            final selected = controller.selectedIds.contains(u.id);
            return FollowMemberRow(
              item: u,
              // 进入选择态后全页展示标签，便于批量判断与多选。
              groupNames: selectionActive ? groups : const [],
              draggable: false,
              selected: selected,
              onToggleSelect: () => controller.toggleSelected(u.id),
              onRemove: hide ? null : () => controller.removeFollow(u),
              onTap: selectionActive ? () => controller.toggleSelected(u.id) : () => _toDetail(u),
              onLongPress: () => controller.showBottomMenu(u),
            );
          });
        },
      ),
    ];
  }

  /// 「未开播」视图的段：紧凑行 / 卡片网格（随全局布局设置）。
  ///
  /// 紧凑行没有分组卡片可拖，行不带状态点（整段都是灰点，纯噪音）也不可拖拽。
  /// 卡片模式的封面 / 标题回退见 [_buildLiveCard]。
  List<PageGridSection> _offlineSections(
    List<FollowUser> offline,
    int count,
    int c,
    bool hide,
    Map<String, List<String>> groupNames,
  ) {
    final cardMode = AppSettingsController.instance.followStyleNotGrid.value == false;
    return [
      GridSection(
        header: _SectionHeader(
          live: false,
          count: offline.length,
          // 段头这句排序说明**必须反映真实的排序方式** ——
          // 设计稿写的是「按最近开播时间排序」，但 `SortMethod`
          // 里根本没有这一项，照抄就是在骗用户。
          sortLabel: controller.sortMap[controller.sortMethod.value],
        ),
        crossAxisCount: cardMode ? c : count,
        itemExtent: cardMode ? PageGridView.kDefaultItemExtent : FollowMemberRow.rowExtent,
        itemCount: offline.length,
        mainAxisSpacing: cardMode ? 12 : 4,
        crossAxisSpacing: 12,
        itemBuilder: (_, i) {
          final u = offline[i];
          final groups = groupNames[u.id] ?? const <String>[];
          if (cardMode) {
            return _buildLiveCard(u, groups);
          }
          return Obx(() {
            final selectionActive = controller.selectedIds.isNotEmpty;
            final selected = controller.selectedIds.contains(u.id);
            return FollowMemberRow(
              item: u,
              groupNames: selectionActive ? groups : const [],
              selected: selected,
              onToggleSelect: () => controller.toggleSelected(u.id),
              onRemove: hide ? null : () => controller.removeFollow(u),
              onTap: selectionActive ? () => controller.toggleSelected(u.id) : () => _toDetail(u),
              onLongPress: () => controller.showBottomMenu(u),
            );
          });
        },
      ),
    ];
  }

  /// 「全部」页的段。
  ///
  /// 选中了某个平台 / 分组时平铺它的成员（[hasActiveFilter]，平台也算、
  /// 幽灵 id 不算）；否则平铺**全部**关注（顺序继承 [list]，直播优先）。
  ///
  /// 曾经的文件夹总览（一组一张可折叠卡片 + 未分组段）已随二级菜单导航移除：
  /// 分组改从第二栏的分组标签进，平铺列表与分组筛选共用一套渲染，
  /// 「全部」页也因此和别的页一样吃关注样式（紧凑 / 卡片）设置。
  List<PageGridSection> _buildGroupedSections(
    int count,
    int c,
    bool hide,
    Map<String, List<String>> groupNames,
  ) {
    if (controller.hasActiveFilter) {
      return _buildFilterSections(
        _filterLabel(controller.activeFilter.value!),
        controller.filteredMembers,
        count,
        c,
        hide,
        groupNames,
      );
    }
    return _buildFilterSections(
      FollowUserController.builtinTags[0],
      controller.visibleList,
      count,
      c,
      hide,
      groupNames,
    );
  }

  /// 筛选态段头上显示的名字：平台取平台名，分组取组名。
  ///
  /// 分组失效（被删 / 调序换 id）时回落空串：此时成员也是空表，
  /// 段头整段被 `PageGridView` 跳过（itemCount==0），不会露出空白标题。
  String _filterLabel(FollowFilter filter) {
    if (filter.kind == FollowSidebarKind.site) {
      return Sites.allSites[filter.id]?.name ?? filter.id;
    }
    return controller.activeGroup?.tag ?? '';
  }

  /// 「全部」页与平台 / 分组筛选共用的平铺段：一个 GridSection，成员不套文件夹卡片。
  ///
  /// 紧凑模式列数/行高与未开播紧凑行一致（[count] / [FollowMemberRow.rowExtent]）；
  /// 卡片模式与「直播中」页同口径（[c] 列 / [PageGridView.kDefaultItemExtent]），
  /// 直接复用 [_buildLiveCard] —— 勾选/长按行为与那一页一致（卡面同样不挂
  /// 取关按钮，要取关切回紧凑模式或进直播间）。
  ///
  /// 段头是 [label]（「全部」/ 平台名 / 组名）+「● N/M 在播」。
  List<PageGridSection> _buildFilterSections(
    String label,
    List<FollowUser> members,
    int count,
    int c,
    bool hide,
    Map<String, List<String>> groupNames,
  ) {
    final liveCount = members.where((u) => u.liveStatus.value == 2).length;
    final cardMode = AppSettingsController.instance.followStyleNotGrid.value == false;
    return [
      GridSection(
        header: _FilterHeader(label: label, live: liveCount, total: members.length),
        crossAxisCount: cardMode ? c : count,
        itemExtent: cardMode ? PageGridView.kDefaultItemExtent : FollowMemberRow.rowExtent,
        itemCount: members.length,
        mainAxisSpacing: cardMode ? 12 : 4,
        crossAxisSpacing: 12,
        itemBuilder: (_, i) {
          final u = members[i];
          final groups = groupNames[u.id] ?? const <String>[];
          if (cardMode) {
            return _buildLiveCard(u, groups);
          }
          return Obx(() {
            final selectionActive = controller.selectedIds.isNotEmpty;
            final selected = controller.selectedIds.contains(u.id);
            return FollowMemberRow(
              item: u,
              groupNames: selectionActive ? groups : const [],
              // 平铺态没有分组卡片可拖，头像不起拖（换组走顶栏「移入分组」）。
              draggable: false,
              selected: selected,
              onToggleSelect: () => controller.toggleSelected(u.id),
              onRemove: hide ? null : () => controller.removeFollow(u),
              onTap: selectionActive ? () => controller.toggleSelected(u.id) : () => _toDetail(u),
              onLongPress: () => controller.showBottomMenu(u),
            );
          });
        },
      ),
    ];
  }

  /// 段头高度。紧凑行视图与平铺段头共用这一个值。
  static const double _kSectionHeaderHeight = 34;

  void _toDetail(FollowUser item) {
    AppNavigator.toLiveRoomDetail(
      site: Sites.allSites[item.siteId]!,
      roomId: item.roomId,
    );
  }

  /// 直播中 / 未开播视图共用的卡面（布局设置选「卡片模式」时）。
  ///
  /// **不挂取关按钮、也不带累计观看时长**（用户要求）：卡面只负责吸引点击进直播间，
  /// 「时长统计」与「取关」两件事统一收在紧凑行里。所以这里既不传
  /// `watchDurationSec`，也不传 `onFollowRemove` —— 直播中的主播要取关，
  /// 走「点卡片 → 直播间 → 取消关注」。
  ///
  /// 未开播的房间没有封面（接口只在直播中下发）：封面区改由 `avatar` 画成
  /// **圆形头像占位**，不再把头像拉满整块封面 —— 拉满和直播画面混在一起，
  /// 一眼分不出在播与否（内置逻辑见 `LiveRoomCard._AvatarCover`）。
  /// 直播中即便封面为空也保持原行为（走 logo 兜底），占位只服务未开播。
  /// 标题同理只在直播中才有，未开播兜底成「未开播」，避免和下方主播名重复。
  Widget _buildLiveCard(FollowUser item, List<String> groupNames) {
    final site = Sites.allSites[item.siteId]!;
    // 逐卡 Obx：勾选态的描边/光晕要靠它当场刷新（外层不会因勾选而重建）
    return Obx(
      () {
        final isLive = item.liveStatus.value == 2;
        final selectionActive = controller.selectedIds.isNotEmpty;
        final selected = controller.selectedIds.contains(item.id);
        return LiveRoomCard(
          site,
          LiveRoomItem(
            roomId: item.roomId,
            title: item.title.value.isEmpty && !isLive ? "未开播" : item.title.value,
            cover: item.cover.value,
            userName: item.displayName,
            online: item.online.value,
          ),
          avatar: isLive ? '' : item.face,
          // 选择态下所有卡片都展示标签，未选中项也必须可比较。
          groupNames: selectionActive ? groupNames : const [],
          onLongPress: () => controller.showBottomMenu(item),
          onTap: selectionActive ? () => controller.toggleSelected(item.id) : null,
          selected: selected,
          onToggleSelect: () => controller.toggleSelected(item.id),
        );
      },
    );
  }
}

/// 让顶栏某个槽位的**宽度**随状态收放（纯绘制，不碰顶栏高度）。
///
/// 右侧那排图标让位时不能只淡出：`AnimatedSwitcher` 会把退场的那一份一直留在
/// 布局里（内部 Stack 取最宽子项），于是宽度要等整段过渡结束才还给 title 槽位，
/// 而搜索框的 `SizeTransition` 同时长跑完 —— 它先长满「被挤窄的宽度」，紧接着
/// 一帧内被迫变宽，看着就是闪一下。
///
/// 曲线与 title 槽位同源：让位时 easeOutCubic 尽早腾地方，让回来时 easeInCubic
/// 等对方先缩走。
class _SlotWidthCollapse extends StatelessWidget {
  /// true = 恢复自身宽度；false = 收到 0 宽（让位）。
  final bool visible;

  final Widget child;

  const _SlotWidthCollapse({
    required this.visible,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: visible ? 1.0 : 0.0),
      duration: FollowUserPage._kSearchAnim,
      curve: visible ? FollowUserPage._kSearchOut : FollowUserPage._kSearchIn,
      builder: (_, factor, inner) => ClipRect(
        child: Align(
          // 贴右边缘收放：图标本来就是朝右边退场的，宽度也朝右收才自然。
          alignment: Alignment.centerRight,
          widthFactor: factor,
          child: inner,
        ),
      ),
      child: child,
    );
  }
}

/// 段头：状态圆点 + 「正在直播 / 未开播」+ 计数。
/// 筛选切换的轻量 Fade-Through 入场过渡。
///
/// 保持单个 [PageGridView] 与 [ScrollController] 常驻，避免双挂载冲突。
class _FilterFadeThrough extends StatefulWidget {
  const _FilterFadeThrough({
    required this.filterKey,
    required this.child,
  });

  final String? filterKey;
  final Widget child;

  @override
  State<_FilterFadeThrough> createState() => _FilterFadeThroughState();
}

class _FilterFadeThroughState extends State<_FilterFadeThrough> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );
  late final Animation<double> _progress = CurvedAnimation(
    parent: _controller,
    curve: Easing.emphasizedDecelerate,
  );

  @override
  void didUpdateWidget(covariant _FilterFadeThrough oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.filterKey != oldWidget.filterKey) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = 1;
      } else {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _progress,
      builder: (context, child) {
        final t = _progress.value;
        return Opacity(
          opacity: 0.2 + 0.8 * t,
          child: Transform.scale(
            scale: 0.98 + 0.02 * t,
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final bool live;
  final int count;

  /// 未开播那段的排序说明。传**当前真实**的排序方式
  /// （`FollowUserController.sortMap[sortMethod]`），不要照抄设计稿的
  /// 「按最近开播时间排序」—— `SortMethod` 里没有这一项。
  final String? sortLabel;
  const _SectionHeader({
    required this.live,
    required this.count,
    this.sortLabel,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return SizedBox(
      height: FollowUserPage._kSectionHeaderHeight,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: live ? scheme.primaryContainer : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AppCorner.full),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: live ? scheme.primary : scheme.onSurfaceVariant.withValues(alpha: 0.6),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  live ? "正在直播" : "未开播",
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: live ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          AppStyle.hGap8,
          Expanded(
            child: Text(
              live ? "$count 个直播间正在播出" : "$count 位主播，按${sortLabel ?? "默认方式"}排序",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: scheme.onSurfaceVariant,
                fontFeatures: kTabularFigures,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 平铺列表的段头：「全部」/ 平台名 / 组名 + 「● N/M 在播」。
class _FilterHeader extends StatelessWidget {
  final String label;
  final int live;
  final int total;

  const _FilterHeader({
    required this.label,
    required this.live,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return SizedBox(
      height: FollowUserPage._kSectionHeaderHeight,
      child: Row(
        children: [
          AppStyle.hGap4,
          // 窄列（侧栏占宽后）下标题 + 计数会超宽，标题要能缩。
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
          ),
          AppStyle.hGap8,
          FollowCountLabel(live: live, total: total),
        ],
      ),
    );
  }
}

/// 段头右侧的计数：`● 3/4 在播`。
///
/// 圆点只在有在播成员时出现并取主题色，零在播就是灰字 `0/3 在播` —— 两种情况下
/// 这段文字的宽度都稳定，不会因为有组在播就把标题挤成省略号。
class FollowCountLabel extends StatelessWidget {
  final int live;
  final int total;

  const FollowCountLabel({
    required this.live,
    required this.total,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: live > 0 ? scheme.primaryContainer.withValues(alpha: 0.7) : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppCorner.full),
      ),
      child: Text.rich(
        TextSpan(
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: live > 0 ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
            fontFeatures: kTabularFigures,
          ),
          children: [
            if (live > 0)
              TextSpan(
                text: '● ',
                style: TextStyle(fontSize: 9.5, color: scheme.primary),
              ),
            TextSpan(text: '$live/$total 在播'),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
