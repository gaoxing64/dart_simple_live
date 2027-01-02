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
import 'package:simple_live_app/widgets/prism_glass_motion.dart';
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
                    final canCollapse = item.children.length >= 19;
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
                              const Spacer(),
                              if (canCollapse)
                                Obx(
                                  () => _CategoryExpandPill(
                                    expanded: item.showAll.value,
                                    onPressed: () {
                                      AppHaptics.selection();
                                      item.showAll.value = !item.showAll.value;
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      content: Obx(
                        () => _AnimatedCategoryGrid(
                          item: item,
                          expanded: item.showAll.value,
                          columns: columns,
                          buildSubCategory: (sub) => buildSubCategory(context, sub),
                          buildShowMore: () => buildShowMore(context, item),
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
    final glass = LiquidGlassScope.of(context);
    final inner = PressSurface(
      fill: glass ? AppPalette.transparent : scheme.secondaryContainer,
      shape: AppShape.md,
      look: PressLook.none,
      onPressed: () {
        AppHaptics.selection();
        item.showAll.value = true;
      },
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          GlyphIcon(
            Glyphs.chevronDown,
            size: 20,
            color: glass ? scheme.onSurface : scheme.onSecondaryContainer,
          ),
          AppStyle.vGap4,
          Text(
            '显示全部',
            maxLines: 1,
            textAlign: TextAlign.center,
            style: AppTextStyle.caption1.of(context, emphasized: true).copyWith(
                  color: glass ? scheme.onSurface : scheme.onSecondaryContainer,
                ),
          ),
        ],
      ),
    );
    return ElasticPress(
      child: ElasticHover(
        child: glass
            ? LiquidGlass(
                style: LiquidGlassStyle.regular(scheme),
                child: inner,
              )
            : inner,
      ),
    );
  }
}

/// 分类分组标题栏右侧的展开/收起胶囊（接入 `ElasticPress` + `ElasticHover` + 旋转箭头）。
class _CategoryExpandPill extends StatelessWidget {
  const _CategoryExpandPill({
    required this.expanded,
    required this.onPressed,
  });

  final bool expanded;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final glass = LiquidGlassScope.of(context);
    final inner = PressSurface(
      fill: glass ? AppPalette.transparent : context.raisedSurfaceLevel.colorOf(scheme),
      shape: AppShape.full,
      look: PressLook.none,
      onPressed: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              expanded ? '收起' : '展开全部',
              style: AppTextStyle.caption1.of(context, emphasized: true).copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(width: 2),
            AnimatedRotation(
              turns: expanded ? 0.5 : 0.0,
              duration: context.motionDuration(const Duration(milliseconds: 240)),
              curve: Curves.easeOutCubic,
              child: GlyphIcon(
                Glyphs.chevronDown,
                size: 14,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
    return ElasticPress(
      child: ElasticHover(
        child: glass
            ? LiquidGlass(
                style: LiquidGlassStyle.regular(scheme),
                child: inner,
              )
            : inner,
      ),
    );
  }
}

/// 分类子项网格：展开/收起时使用 `AnimatedSize` 顺滑伸展高度，
/// 新展开的子项配合 `PrismGlassArrival` 呈现 Liquid Glass 虚化聚焦入场。
class _AnimatedCategoryGrid extends StatelessWidget {
  const _AnimatedCategoryGrid({
    required this.item,
    required this.expanded,
    required this.columns,
    required this.buildSubCategory,
    required this.buildShowMore,
  });

  final AppLiveCategory item;
  final bool expanded;
  final int columns;
  final Widget Function(LiveSubCategory) buildSubCategory;
  final Widget Function() buildShowMore;

  @override
  Widget build(BuildContext context) {
    final hasOverflow = item.children.length >= 19;
    final children = !hasOverflow
        ? item.children.map(buildSubCategory).toList()
        : expanded
            ? [
                for (var idx = 0; idx < item.children.length; idx++)
                  if (idx < 15)
                    buildSubCategory(item.children[idx])
                  else
                    PrismGlassArrival(
                      key: ValueKey('cat-${item.id}-${item.children[idx].id}'),
                      transitionToken: 1,
                      maxBlurSigma: 4.5,
                      child: buildSubCategory(item.children[idx]),
                    ),
              ]
            : [
                ...item.take15.map(buildSubCategory),
                buildShowMore(),
              ];

    return AnimatedSize(
      duration: context.motionDuration(const Duration(milliseconds: 280)),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: GridView(
        shrinkWrap: true,
        padding: AppStyle.edgeInsetsV8,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          mainAxisExtent: 86,
        ),
        children: children,
      ),
    );
  }
}
