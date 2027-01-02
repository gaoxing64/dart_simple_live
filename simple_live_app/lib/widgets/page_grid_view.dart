import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/controller/base_controller.dart';
import 'package:simple_live_app/widgets/load_more_failed_bar.dart';
import 'package:simple_live_app/widgets/page_auto_load.dart';
import 'package:simple_live_app/widgets/page_end_bar.dart';
import 'package:simple_live_app/widgets/skeleton.dart';
import 'package:simple_live_app/widgets/status/app_empty_widget.dart';
import 'package:simple_live_app/widgets/status/app_error_widget.dart';
import 'package:simple_live_app/widgets/status/app_loadding_widget.dart';
import 'package:simple_live_app/widgets/ticker_offstage.dart';

/// 分段模式的段基类：段头跨整行渲染在这一段上方；为空则不渲染。
abstract class PageGridSection {
  final Widget? header;
  final bool pinnedHeader;

  const PageGridSection({
    this.header,
    this.pinnedHeader = false,
  });
}

class GridSection extends PageGridSection {
  final int crossAxisCount;
  final double itemExtent;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double mainAxisSpacing;
  final double crossAxisSpacing;
  const GridSection({
    required this.crossAxisCount,
    required this.itemExtent,
    required this.itemCount,
    required this.itemBuilder,
    super.header,
    super.pinnedHeader,
    this.mainAxisSpacing = 0,
    this.crossAxisSpacing = 0,
  });
}

class BoxSection extends PageGridSection {
  final Widget child;
  const BoxSection({
    required this.child,
    super.header,
    super.pinnedHeader,
  });
}

/// 基于 `prism_ui` 原生 `RefreshScrollView` / `SliverRefresh` 的分页网格视图。
class PageGridView extends StatefulWidget {
  final BasePageController pageController;
  final IndexedWidgetBuilder? itemBuilder;
  final EdgeInsets? padding;
  final bool firstRefresh;
  final Function()? onLoginSuccess;
  final bool showPageLoadding;
  final String? loadingLabel;
  final bool showEndBar;
  final double crossAxisSpacing;
  final double mainAxisSpacing;
  final int crossAxisCount;
  final List<PageGridSection>? sections;
  final IndexedWidgetBuilder? skeletonBuilder;
  final double itemExtent;
  final ScrollController? scrollOverride;
  final ScrollViewKeyboardDismissBehavior keyboardDismissBehavior;

  const PageGridView({
    this.itemBuilder,
    required this.pageController,
    this.padding,
    this.firstRefresh = false,
    this.showPageLoadding = true,
    this.loadingLabel = '正在加载…',
    this.showEndBar = false,
    this.onLoginSuccess,
    this.crossAxisSpacing = 0.0,
    this.mainAxisSpacing = 0.0,
    this.skeletonBuilder,
    this.itemExtent = kDefaultItemExtent,
    this.crossAxisCount = 1,
    this.sections,
    this.scrollOverride,
    this.keyboardDismissBehavior = ScrollViewKeyboardDismissBehavior.manual,
    super.key,
  }) : assert(
          itemBuilder != null || sections != null,
          'PageGridView 需要 itemBuilder（单段模式）或 sections（分段模式）之一',
        );

  static const double _cardSkeletonMinExtent = 160;
  static const double kDefaultItemExtent = 168;

  static double floatingBarInsetOf(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    return mediaQuery.padding.bottom - mediaQuery.viewPadding.bottom;
  }

  @override
  State<PageGridView> createState() => _PageGridViewState();
}

class _PageGridViewState extends State<PageGridView> {
  @override
  void initState() {
    super.initState();
    if (widget.scrollOverride == null) {
      widget.pageController.attachRefreshHandler(
        () => widget.pageController.refreshData(),
      );
    }
    if (widget.firstRefresh) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.pageController.list.isEmpty && !widget.pageController.loadding) {
          widget.pageController.refreshData();
        }
      });
    }
  }

  Widget _buildSkeleton(BuildContext context, int index) {
    if (widget.skeletonBuilder != null) {
      return widget.skeletonBuilder!(context, index);
    }
    return widget.itemExtent >= PageGridView._cardSkeletonMinExtent
        ? const LiveRoomCardSkeleton()
        : const ListRowSkeleton();
  }

  List<Widget> _buildSectionSlivers(
    BuildContext context,
    EdgeInsets gridPadding,
  ) {
    final list = <Widget>[];
    final scheme = context.colorScheme;
    final horizontal = EdgeInsets.only(
      left: gridPadding.left,
      right: gridPadding.right,
    );
    final visible = widget.sections!.where((s) => s is! GridSection || s.itemCount > 0).toList();
    for (var i = 0; i < visible.length; i++) {
      final section = visible[i];
      final isFirst = i == 0;
      final isLast = i == visible.length - 1;
      if (section.header != null && section.pinnedHeader) {
        final topGap = isFirst ? gridPadding.top : widget.mainAxisSpacing;
        if (topGap > 0) {
          list.add(SliverToBoxAdapter(child: SizedBox(height: topGap)));
        }
        final Widget? contentSliver = switch (section) {
          final BoxSection box => SliverPadding(
              padding: horizontal,
              sliver: SliverToBoxAdapter(child: box.child),
            ),
          final GridSection grid => SliverPadding(
              padding: horizontal,
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: grid.crossAxisCount,
                  mainAxisSpacing: grid.mainAxisSpacing,
                  crossAxisSpacing: grid.crossAxisSpacing,
                  mainAxisExtent: grid.itemExtent,
                ),
                delegate: SliverChildBuilderDelegate(
                  grid.itemBuilder,
                  childCount: grid.itemCount,
                ),
              ),
            ),
          _ => null,
        };
        list.add(
          SliverMainAxisGroup(
            slivers: [
              PinnedHeaderSliver(
                child: ColoredBox(
                  color: SurfaceLevel.page.colorOf(scheme),
                  child: Padding(
                    padding: horizontal,
                    child: section.header!,
                  ),
                ),
              ),
              if (contentSliver != null) contentSliver,
            ],
          ),
        );
      } else {
        if (section.header != null) {
          list.add(
            SliverPadding(
              padding: horizontal.copyWith(
                top: isFirst ? gridPadding.top : widget.mainAxisSpacing,
              ),
              sliver: SliverToBoxAdapter(child: section.header),
            ),
          );
        } else if (!isFirst) {
          list.add(
            SliverToBoxAdapter(child: SizedBox(height: widget.mainAxisSpacing)),
          );
        }
        if (section case final BoxSection box) {
          list.add(
            SliverPadding(
              padding: horizontal.copyWith(
                top: isFirst && section.header == null ? gridPadding.top : 0,
              ),
              sliver: SliverToBoxAdapter(child: box.child),
            ),
          );
        } else if (section case final GridSection grid) {
          list.add(
            SliverPadding(
              padding: horizontal.copyWith(
                top: isFirst && section.header == null ? gridPadding.top : 0,
              ),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: grid.crossAxisCount,
                  mainAxisSpacing: grid.mainAxisSpacing,
                  crossAxisSpacing: grid.crossAxisSpacing,
                  mainAxisExtent: grid.itemExtent,
                ),
                delegate: SliverChildBuilderDelegate(
                  grid.itemBuilder,
                  childCount: grid.itemCount,
                ),
              ),
            ),
          );
        }
      }
      if (isLast && gridPadding.bottom > 0) {
        list.add(
          SliverToBoxAdapter(child: SizedBox(height: gridPadding.bottom)),
        );
      }
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    var effectivePadding = widget.padding;
    if (effectivePadding != null) {
      final floatingBarInset = PageGridView.floatingBarInsetOf(context);
      if (floatingBarInset > 0) {
        effectivePadding = effectivePadding.copyWith(
          bottom: effectivePadding.bottom + floatingBarInset,
        );
      }
    }
    final gridPadding = effectivePadding ?? EdgeInsets.zero;
    final activeScrollController = widget.scrollOverride ?? widget.pageController.scrollController;
    return Obx(
      () {
        final pc = widget.pageController;
        final childCount = pc.list.length + (pc.loadingMore.value ? widget.crossAxisCount * 2 : 0);
        return Stack(
          children: [
            AutoLoadOnScroll(
              pageController: pc,
              child: RefreshScrollView(
                controller: activeScrollController,
                padding: EdgeInsets.zero,
                semanticChildCount: childCount,
                refreshing: pc.pageLoadding.value,
                label: '下拉刷新',
                refreshingLabel: '正在刷新…',
                onRefresh: () async {
                  await pc.refreshData();
                },
                sliver: SliverMainAxisGroup(
                  slivers: [
                    if (widget.sections == null)
                      SliverPadding(
                        padding: gridPadding,
                        sliver: SliverGrid(
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: widget.crossAxisCount,
                            mainAxisSpacing: widget.mainAxisSpacing,
                            crossAxisSpacing: widget.crossAxisSpacing,
                            mainAxisExtent: widget.itemExtent,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              if (index >= pc.list.length) {
                                return _buildSkeleton(context, index);
                              }
                              return widget.itemBuilder!(context, index);
                            },
                            childCount: childCount,
                          ),
                        ),
                      )
                    else
                      ..._buildSectionSlivers(context, gridPadding),
                    if (pc.showLoadMoreFailedBar)
                      SliverPadding(
                        padding: EdgeInsets.only(bottom: gridPadding.bottom),
                        sliver: SliverToBoxAdapter(
                          child: LoadMoreFailedBar(pageController: pc),
                        ),
                      ),
                    if (widget.showEndBar && pc.showEndBar)
                      SliverPadding(
                        padding: EdgeInsets.only(bottom: gridPadding.bottom),
                        sliver: const SliverToBoxAdapter(child: PageEndBar()),
                      ),
                  ],
                ),
              ),
            ),
            TickerOffstage(
              offstage: !pc.pageEmpty.value,
              child: AppEmptyWidget(
                onRefresh: () => pc.refreshData(),
              ),
            ),
            TickerOffstage(
              offstage: !(widget.showPageLoadding &&
                  pc.list.isEmpty &&
                  !pc.pageEmpty.value &&
                  !pc.pageError.value &&
                  (pc.pageLoadding.value || widget.firstRefresh)),
              child: AppLoaddingWidget(label: widget.loadingLabel),
            ),
            TickerOffstage(
              offstage: !pc.pageError.value,
              child: AppErrorWidget(
                errorMsg: pc.errorMsg.value,
                onRefresh: () => pc.refreshData(),
              ),
            ),
          ],
        );
      },
    );
  }
}
