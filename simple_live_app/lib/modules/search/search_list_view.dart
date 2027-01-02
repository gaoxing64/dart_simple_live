import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/modules/search/search_list_controller.dart';
import 'package:simple_live_app/routes/app_navigation.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/keep_alive_wrapper.dart';
import 'package:simple_live_app/widgets/live_room_card.dart';
import 'package:simple_live_app/widgets/net_image.dart';
import 'package:simple_live_app/widgets/page_grid_view.dart';
import 'package:simple_live_app/widgets/shadow_card.dart';
import 'package:simple_live_app/widgets/skeleton.dart';

class SearchListView extends StatelessWidget {
  final String tag;
  const SearchListView(this.tag, {super.key});
  SearchListController get controller => Get.find<SearchListController>(tag: tag);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final roomRowCount = AppStyle.gridRowCount(
      width,
      itemWidth: 200,
      minCount: 2,
    );
    final userRowCount = AppStyle.gridRowCount(
      width,
      itemWidth: 500,
      minCount: 1,
    );
    final bottomInset = BottomPadding.of(context, minimum: 12);
    return KeepAliveWrapper(
      child: Obx(
        () => controller.searchMode.value == 0
            ? PageGridView(
                pageController: controller,
                padding: AppStyle.edgeInsetsA12.copyWith(bottom: bottomInset),
                firstRefresh: false,
                showEndBar: true,
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                crossAxisCount: roomRowCount,
                showPageLoadding: true,
                itemBuilder: (_, i) {
                  var item = controller.list[i] as LiveRoomItem;
                  return LiveRoomCard(controller.site, item);
                },
              )
            : PageGridView(
                padding: AppStyle.edgeInsetsA12.copyWith(bottom: bottomInset),
                mainAxisSpacing: 8,
                crossAxisSpacing: 12,
                crossAxisCount: userRowCount,
                pageController: controller,
                firstRefresh: false,
                showEndBar: true,
                showPageLoadding: true,
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                itemExtent: 76,
                skeletonBuilder: (_, __) => const ListRowSkeleton(),
                itemBuilder: (context, i) {
                  final item = controller.list[i] as LiveAnchorItem;
                  final scheme = context.colorScheme;
                  return ShadowCard(
                    radius: AppCorner.lg,
                    onTap: () {
                      AppNavigator.toLiveRoomDetail(site: controller.site, roomId: item.roomId);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Row(
                        children: [
                          NetImage(
                            item.avatar,
                            width: 48,
                            height: 48,
                            borderRadius: 24,
                          ),
                          AppStyle.hGap12,
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.userName.orPlaceholder(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                    color: scheme.onSurface,
                                  ),
                                ),
                                AppStyle.vGap4,
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: item.liveStatus ? scheme.primaryContainer : scheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(AppCorner.full),
                                  ),
                                  child: Text(
                                    item.liveStatus ? "直播中" : "未开播",
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: item.liveStatus ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          GlyphIcon(Glyphs.chevronForward, size: 16, color: scheme.onSurfaceVariant),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
