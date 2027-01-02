import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/modules/category/detail/category_detail_controller.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/keep_alive_wrapper.dart';
import 'package:simple_live_app/widgets/live_room_card.dart';
import 'package:simple_live_app/widgets/page_grid_view.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';

class CategoryDetailPage extends GetView<CategoryDetailController> {
  const CategoryDetailPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppStyle.gridRowCount(
      MediaQuery.sizeOf(context).width,
      itemWidth: 200,
      minCount: 2,
    );
    return PrismPageScaffold(
      title: controller.subCategory.name,
      body: KeepAliveWrapper(
        child: PageGridView(
          pageController: controller,
          padding: AppStyle.edgeInsetsA12.copyWith(
            bottom: BottomPadding.of(context, minimum: 12),
          ),
          firstRefresh: true,
          showEndBar: true,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          crossAxisCount: c,
          itemBuilder: (_, i) {
            final item = controller.list[i];
            return LiveRoomCard(controller.site, item);
          },
        ),
      ),
    );
  }
}
