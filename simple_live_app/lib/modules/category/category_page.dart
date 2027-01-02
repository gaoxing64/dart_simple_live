import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/category/category_controller.dart';
import 'package:simple_live_app/modules/category/category_list_controller.dart';
import 'package:simple_live_app/modules/category/category_list_view.dart';
import 'package:simple_live_app/modules/indexed/indexed_controller.dart';
import 'package:simple_live_app/widgets/collapsible_top_bar_scaffold.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/prism_site_tab_bar.dart';

class CategoryPage extends GetView<CategoryController> {
  const CategoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller.tabController,
      builder: (context, _) {
        final sites = Sites.supportSites;
        final int index = controller.tabController.index;
        final String? siteId = (index >= 0 && index < sites.length) ? sites[index].id : null;
        final CategoryListController? listController =
            siteId != null && Get.isRegistered<CategoryListController>(tag: siteId)
                ? Get.find<CategoryListController>(tag: siteId)
                : null;
        final scaffold = CollapsibleTopBarScaffold(
          appBar: _buildAppBar(),
          body: _buildBody(),
          collapseSource: Get.find<IndexedController>(),
        );
        if (listController == null) {
          return scaffold;
        }
        return PrimaryScrollController(
          controller: listController.scrollController,
          child: scaffold,
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return PrismPageAppBar(
      height: 56,
      centerTitle: false,
      titleSpacing: 4,
      titleWidget: PrismSiteTabBar(controller: controller.tabController),
    );
  }

  Widget _buildBody() {
    return TabBarView(
      controller: controller.tabController,
      children: Sites.supportSites.map((e) => CategoryListView(e.id)).toList(),
    );
  }
}
