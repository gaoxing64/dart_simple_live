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

/// 基于 `prism_ui` 原生 `RefreshScrollView` 的分页列表视图。
class PageListView extends StatefulWidget {
  final BasePageController pageController;
  final IndexedWidgetBuilder itemBuilder;
  final IndexedWidgetBuilder? separatorBuilder;
  final EdgeInsets? padding;
  final bool firstRefresh;
  final Function()? onLoginSuccess;
  final bool showPageLoadding;
  final String? loadingLabel;
  final bool showEndBar;
  final IndexedWidgetBuilder? skeletonBuilder;
  final ScrollViewKeyboardDismissBehavior keyboardDismissBehavior;

  const PageListView({
    required this.itemBuilder,
    required this.pageController,
    this.padding,
    this.firstRefresh = false,
    this.showPageLoadding = true,
    this.loadingLabel = '正在加载…',
    this.showEndBar = false,
    this.separatorBuilder,
    this.onLoginSuccess,
    this.skeletonBuilder,
    this.keyboardDismissBehavior = ScrollViewKeyboardDismissBehavior.manual,
    super.key,
  });

  @override
  State<PageListView> createState() => _PageListViewState();
}

class _PageListViewState extends State<PageListView> {
  @override
  void initState() {
    super.initState();
    widget.pageController.attachRefreshHandler(
      () => widget.pageController.refreshData(),
    );
    if (widget.firstRefresh) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.pageController.list.isEmpty && !widget.pageController.loadding) {
          widget.pageController.refreshData();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    var effectivePadding = widget.padding;
    if (effectivePadding != null) {
      final mediaQuery = MediaQuery.of(context);
      final floatingBarInset = mediaQuery.padding.bottom - mediaQuery.viewPadding.bottom;
      if (floatingBarInset > 0) {
        effectivePadding = effectivePadding.copyWith(
          bottom: effectivePadding.bottom + floatingBarInset,
        );
      }
    }
    return Obx(() {
      final pc = widget.pageController;
      final listLength = pc.list.length;
      final skeletonCount = pc.loadingMore.value ? 3 : 0;
      final showRetry = pc.showLoadMoreFailedBar;
      final showEnd = widget.showEndBar && pc.showEndBar;
      final tailCount = (showRetry ? 1 : 0) + (showEnd ? 1 : 0);
      final totalCount = listLength + skeletonCount + tailCount;
      return Stack(
        children: [
          AutoLoadOnScroll(
            pageController: pc,
            child: RefreshScrollView(
              controller: pc.scrollController,
              padding: effectivePadding ?? EdgeInsets.zero,
              semanticChildCount: totalCount,
              refreshing: pc.pageLoadding.value,
              label: '下拉刷新',
              refreshingLabel: '正在刷新…',
              onRefresh: () async {
                await pc.refreshData();
              },
              sliver: SliverList.separated(
                itemCount: totalCount,
                itemBuilder: (context, index) {
                  if (showRetry && index == listLength + skeletonCount) {
                    return LoadMoreFailedBar(pageController: pc);
                  }
                  if (showEnd && index == listLength + skeletonCount + (showRetry ? 1 : 0)) {
                    return const PageEndBar();
                  }
                  if (index >= listLength) {
                    return widget.skeletonBuilder?.call(context, index) ?? const ListRowSkeleton();
                  }
                  return widget.itemBuilder(context, index);
                },
                separatorBuilder: widget.separatorBuilder ?? (context, i) => const SizedBox(),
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
    });
  }
}
