import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/modules/category/category_list_controller.dart';
import 'package:simple_live_app/routes/app_navigation.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/keep_alive_wrapper.dart';
import 'package:simple_live_app/widgets/net_image.dart';
import 'package:simple_live_app/widgets/shadow_card.dart';
import 'package:simple_live_app/widgets/status/app_empty_widget.dart';
import 'package:simple_live_app/widgets/status/app_error_widget.dart';
import 'package:simple_live_app/widgets/status/app_loadding_widget.dart';
import 'package:simple_live_app/widgets/ticker_offstage.dart';
import 'package:sticky_headers/sticky_headers.dart';

class CategoryListView extends StatefulWidget {
  final String tag;
  const CategoryListView(this.tag, {super.key});

  @override
  State<CategoryListView> createState() => _CategoryListViewState();
}

class _CategoryListViewState extends State<CategoryListView> {
  CategoryListController get controller => Get.find<CategoryListController>(tag: widget.tag);

  @override
  void initState() {
    super.initState();
    controller.attachRefreshHandler(() => controller.refreshData());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && controller.list.isEmpty && !controller.loadding) {
        controller.refreshData();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final pageBg = SurfaceLevel.page.colorOf(scheme);
    final bottomInset = BottomPadding.of(context, minimum: 12);
    final columns = AppStyle.gridRowCount(
      MediaQuery.sizeOf(context).width,
      itemWidth: 88,
      minCount: 3,
    );
    return KeepAliveWrapper(
      child: Obx(
        () {
          final showInitialLoading =
              controller.list.isEmpty && !controller.pageEmpty.value && !controller.pageError.value;
          return Stack(
            children: [
              RefreshScrollView(
                controller: controller.scrollController,
                padding: AppStyle.edgeInsetsA12.copyWith(bottom: bottomInset),
                semanticChildCount: controller.list.length,
                refreshing: controller.pageLoadding.value,
                label: '下拉刷新',
                refreshingLabel: '正在刷新…',
                onRefresh: () async {
                  await controller.refreshData();
                },
                sliver: SliverList.builder(
                  itemCount: controller.list.length,
                  itemBuilder: (_, i) {
                    final item = controller.list[i];
                    return StickyHeader(
                      header: ColoredBox(
                        color: pageBg,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
                          child: Row(
                            children: [
                              Text(
                                item.name,
                                style: AppTextStyle.headline.of(context).copyWith(
                                      color: scheme.onSurface,
                                    ),
                              ),
                              AppStyle.hGap8,
                              DecoratedBox(
                                decoration: ShapeDecoration(
                                  color: scheme.surfaceContainerHighest,
                                  shape: AppShape.full,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    item.children.length.humanizedCount(locale: 'zh_CN'),
                                    style: AppTextStyle.caption2.of(context, emphasized: true).copyWith(
                                          color: scheme.onSurfaceVariant,
                                          fontFeatures: kTabularFigures,
                                        ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      content: Obx(
                        () => GridView(
                          shrinkWrap: true,
                          padding: AppStyle.edgeInsetsV8,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: columns,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            mainAxisExtent: 86,
                          ),
                          children: item.showAll.value
                              ? item.children.map((e) => buildSubCategory(context, e)).toList()
                              : (item.take15.map((e) => buildSubCategory(context, e)).toList()
                                ..add(buildShowMore(context, item))),
                        ),
                      ),
                    );
                  },
                ),
              ),
              TickerOffstage(
                offstage: !controller.pageEmpty.value,
                child: AppEmptyWidget(
                  onRefresh: () => controller.refreshData(),
                ),
              ),
              TickerOffstage(
                offstage: !showInitialLoading,
                child: const AppLoaddingWidget(label: '正在加载分类…'),
              ),
              TickerOffstage(
                offstage: !controller.pageError.value,
                child: AppErrorWidget(
                  errorMsg: controller.errorMsg.value,
                  onRefresh: () => controller.refreshData(),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget buildSubCategory(BuildContext context, LiveSubCategory item) {
    final scheme = context.colorScheme;
    return ShadowCard(
      radius: AppCorner.md,
      onTap: () {
        AppNavigator.toCategoryDetail(site: controller.site, category: item);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            NetImage(
              item.pic ?? '',
              width: 40,
              height: 40,
              borderRadius: AppCorner.sm,
            ),
            const SizedBox(height: 6),
            Text(
              item.name,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppTextStyle.caption1.of(context).copyWith(
                    color: scheme.onSurface,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildShowMore(BuildContext context, AppLiveCategory item) {
    final scheme = context.colorScheme;
    return ShadowCard(
      radius: AppCorner.md,
      color: scheme.secondaryContainer,
      onTap: () {
        AppHaptics.selection();
        item.showAll.value = true;
      },
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          GlyphIcon(
            Glyphs.chevronDown,
            size: 20,
            color: scheme.onSecondaryContainer,
          ),
          AppStyle.vGap4,
          Text(
            '显示全部',
            maxLines: 1,
            textAlign: TextAlign.center,
            style: AppTextStyle.caption1.of(context, emphasized: true).copyWith(color: scheme.onSecondaryContainer),
          ),
        ],
      ),
    );
  }
}
