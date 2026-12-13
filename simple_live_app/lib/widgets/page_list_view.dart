import 'package:easy_refresh/easy_refresh.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/controller/base_controller.dart';
import 'package:simple_live_app/widgets/load_more_failed_bar.dart';
import 'package:simple_live_app/widgets/page_auto_load.dart';
import 'package:simple_live_app/widgets/page_end_bar.dart';
import 'package:simple_live_app/widgets/skeleton.dart';
import 'package:simple_live_app/widgets/ticker_offstage.dart';
import 'package:simple_live_app/widgets/status/app_empty_widget.dart';
import 'package:simple_live_app/widgets/status/app_error_widget.dart';
import 'package:simple_live_app/widgets/status/app_loadding_widget.dart';
import 'package:get/get.dart';

class PageListView extends StatelessWidget {
  final BasePageController pageController;
  final IndexedWidgetBuilder itemBuilder;
  final IndexedWidgetBuilder? separatorBuilder;
  final EdgeInsets? padding;
  final bool firstRefresh;
  final Function()? onLoginSuccess;
  final bool showPageLoadding;

  /// 是否在列表已到底时展示「已到底」提示条，语义同 [PageGridView.showEndBar]。
  final bool showEndBar;

  /// 加载下一页时底部占位的骨架，默认使用列表行骨架
  final IndexedWidgetBuilder? skeletonBuilder;
  final ScrollViewKeyboardDismissBehavior keyboardDismissBehavior;
  const PageListView({
    required this.itemBuilder,
    required this.pageController,
    this.padding,
    this.firstRefresh = false,
    this.showPageLoadding = false,
    this.showEndBar = false,
    this.separatorBuilder,
    this.onLoginSuccess,
    this.skeletonBuilder,
    this.keyboardDismissBehavior = ScrollViewKeyboardDismissBehavior.manual,
    super.key,
  });

  /// 距底部多远开始自动加载下一页见 [kAutoLoadExtent]。

  @override
  Widget build(BuildContext context) {
    var effectivePadding = padding;
    if (effectivePadding != null) {
      // 悬浮底栏（Scaffold.extendBody）会把底栏高度计入 body 的
      // MediaQuery.padding.bottom；调用方传入显式 padding 会覆盖它，
      // 这里把这段额外高度补回 padding.bottom，避免最后一项被悬浮底栏遮住。
      var mediaQuery = MediaQuery.of(context);
      var floatingBarInset = mediaQuery.padding.bottom - mediaQuery.viewPadding.bottom;
      if (floatingBarInset > 0) {
        effectivePadding = effectivePadding.copyWith(
          bottom: effectivePadding.bottom + floatingBarInset,
        );
      }
    }
    return Obx(() {
      // 在 Obx 内取一次，保证 itemCount 与 itemBuilder 使用同一组索引，
      // 避免两处各自读 list.length / loadingMore 造成漂移
      final listLength = pageController.list.length;
      final skeletonCount = pageController.loadingMore.value ? 3 : 0;
      final showRetry = pageController.showLoadMoreFailedBar;
      final showEnd = showEndBar && pageController.showEndBar;
      // 尾部条目（重试条 / 到底条）排在骨架之后，两者互斥不会同时出现
      final tailCount = (showRetry ? 1 : 0) + (showEnd ? 1 : 0);
      final scheme = Theme.of(context).colorScheme;
      return Stack(
        children: [
          AutoLoadOnScroll(
            pageController: pageController,
            child: EasyRefresh(
              header: MaterialHeader(
                processedDuration: const Duration(milliseconds: 400),
                backgroundColor: scheme.surfaceContainerHigh,
                color: scheme.primary,
              ),
              scrollController: pageController.scrollController,
              controller: pageController.easyRefreshController,
              refreshOnStart: firstRefresh,
              onRefresh: pageController.refreshData,
              child: ListView.separated(
                controller: pageController.scrollController,
                keyboardDismissBehavior: keyboardDismissBehavior,
                padding: effectivePadding,
                itemCount: listLength + skeletonCount + tailCount,
                itemBuilder: (context, index) {
                  if (showRetry && index == listLength + skeletonCount) {
                    return LoadMoreFailedBar(pageController: pageController);
                  }
                  if (showEnd && index == listLength + skeletonCount + (showRetry ? 1 : 0)) {
                    return const PageEndBar();
                  }
                  if (index >= listLength) {
                    return skeletonBuilder?.call(context, index) ?? const ListRowSkeleton();
                  }
                  return itemBuilder(context, index);
                },
                separatorBuilder: separatorBuilder ?? (context, i) => const SizedBox(),
              ),
            ),
          ),
          TickerOffstage(
            offstage: !pageController.pageEmpty.value,
            child: AppEmptyWidget(
              onRefresh: () => pageController.refreshData(),
            ),
          ),
          TickerOffstage(
            offstage: !(showPageLoadding && pageController.pageLoadding.value),
            child: const AppLoaddingWidget(),
          ),
          TickerOffstage(
            offstage: !pageController.pageError.value,
            child: AppErrorWidget(
              errorMsg: pageController.errorMsg.value,
              onRefresh: () => pageController.refreshData(),
            ),
          ),
        ],
      );
    });
  }
}
