import 'package:easy_refresh/easy_refresh.dart';
import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/modules/category/category_list_controller.dart';
import 'package:simple_live_app/routes/app_navigation.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/keep_alive_wrapper.dart';
import 'package:simple_live_app/widgets/net_image.dart';
import 'package:simple_live_app/widgets/shadow_card.dart';
import 'package:sticky_headers/sticky_headers.dart';

class CategoryListView extends StatelessWidget {
  final String tag;
  const CategoryListView(this.tag, {super.key});
  CategoryListController get controller => Get.find<CategoryListController>(tag: tag);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bottomInset = BottomPadding.of(context, minimum: 12);
    final columns = AppStyle.gridRowCount(
      MediaQuery.sizeOf(context).width,
      itemWidth: 88,
      minCount: 3,
    );
    return KeepAliveWrapper(
      child: Obx(
        () => EasyRefresh(
          refreshOnStart: true,
          controller: controller.easyRefreshController,
          onRefresh: controller.refreshData,
          header: MaterialHeader(
            processedDuration: const Duration(milliseconds: 400),
            backgroundColor: scheme.surfaceContainerHigh,
            color: scheme.primary,
          ),
          child: ListView.builder(
            padding: AppStyle.edgeInsetsA12.copyWith(bottom: bottomInset),
            itemCount: controller.list.length,
            controller: controller.scrollController,
            itemBuilder: (_, i) {
              final item = controller.list[i];
              return StickyHeader(
                header: Container(
                  padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
                  color: scheme.surface,
                  child: Row(
                    children: [
                      Text(
                        item.name,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      AppStyle.hGap8,
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: M3EShape.radiusFull,
                        ),
                        child: Text(
                          item.children.length.humanizedCount(locale: 'zh_CN'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                            fontFeatures: kTabularFigures,
                          ),
                        ),
                      ),
                    ],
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
      ),
    );
  }

  Widget buildSubCategory(BuildContext context, LiveSubCategory item) {
    final scheme = Theme.of(context).colorScheme;
    return ShadowCard(
      radius: M3EShape.large,
      onTap: () {
        AppNavigator.toCategoryDetail(site: controller.site, category: item);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            NetImage(
              item.pic ?? "",
              width: 40,
              height: 40,
              borderRadius: M3EShape.medium,
            ),
            const SizedBox(height: 6),
            Text(
              item.name,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildShowMore(BuildContext context, AppLiveCategory item) {
    final scheme = Theme.of(context).colorScheme;
    return ShadowCard(
      radius: M3EShape.large,
      color: scheme.secondaryContainer,
      onTap: () {
        M3EHaptics.selection();
        item.showAll.value = true;
      },
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Remix.arrow_down_s_line,
            size: 22,
            color: scheme.onSecondaryContainer,
          ),
          AppStyle.vGap4,
          Text(
            "显示全部",
            maxLines: 1,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: scheme.onSecondaryContainer,
            ),
          ),
        ],
      ),
    );
  }
}
