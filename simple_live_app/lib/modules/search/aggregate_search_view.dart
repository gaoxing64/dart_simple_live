import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/modules/search/aggregate_search_controller.dart';
import 'package:simple_live_app/routes/app_navigation.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/live_room_card.dart';
import 'package:simple_live_app/widgets/net_image.dart';
import 'package:simple_live_app/widgets/page_grid_view.dart';
import 'package:simple_live_app/widgets/shadow_card.dart';
import 'package:simple_live_app/widgets/skeleton.dart';

class AggregateSearchView extends StatelessWidget {
  const AggregateSearchView({super.key});

  AggregateSearchController get controller => Get.find<AggregateSearchController>(tag: AggregateSearchController.tag);

  Widget _itemWidget(BuildContext context, AggregateSearchItem item) {
    final room = item.room;
    if (room != null) {
      return LiveRoomCard(item.site, room);
    }
    final anchor = item.anchor;
    if (anchor == null) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;

    return ShadowCard(
      radius: M3EShape.large,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        leading: NetImage(
          anchor.avatar,
          width: 48,
          height: 48,
          borderRadius: 24,
        ),
        title: Text(
          anchor.userName.orPlaceholder(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w500,
            color: scheme.onSurface,
          ),
        ),
        subtitle: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(item.site.logo, width: 14, height: 14),
            AppStyle.hGap4,
            Flexible(
              child: Text(
                item.site.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ),
            AppStyle.hGap8,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: anchor.liveStatus ? scheme.primaryContainer : scheme.surfaceContainerHighest,
                borderRadius: M3EShape.radiusFull,
              ),
              child: Text(
                anchor.liveStatus ? "直播中" : "未开播",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: anchor.liveStatus ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
        onTap: () {
          AppNavigator.toLiveRoomDetail(
            site: item.site,
            roomId: anchor.roomId,
          );
        },
      ),
    );
  }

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

    return Obx(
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
              itemBuilder: (ctx, index) => _itemWidget(ctx, controller.list[index]),
            )
          : PageGridView(
              pageController: controller,
              padding: AppStyle.edgeInsetsA12.copyWith(bottom: bottomInset),
              firstRefresh: false,
              showEndBar: true,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              mainAxisSpacing: 8,
              crossAxisSpacing: 12,
              crossAxisCount: userRowCount,
              itemExtent: 76,
              showPageLoadding: true,
              skeletonBuilder: (_, __) => const ListRowSkeleton(),
              itemBuilder: (ctx, index) => _itemWidget(ctx, controller.list[index]),
            ),
    );
  }
}
