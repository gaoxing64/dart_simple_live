import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/home/home_controller.dart';
import 'package:simple_live_app/modules/home/home_list_controller.dart';
import 'package:simple_live_app/modules/home/home_list_view.dart';
import 'package:simple_live_app/modules/indexed/indexed_controller.dart';
import 'package:simple_live_app/widgets/collapsible_top_bar_scaffold.dart';
import 'package:simple_live_app/widgets/expressive_site_tab_bar.dart';

class HomePage extends GetView<HomeController> {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller.tabController,
      builder: (context, _) {
        final sites = Sites.supportSites;
        final int index = controller.tabController.index;
        final String? siteId = (index >= 0 && index < sites.length) ? sites[index].id : null;
        final HomeListController? listController = siteId != null && Get.isRegistered<HomeListController>(tag: siteId)
            ? Get.find<HomeListController>(tag: siteId)
            : null;
        final scaffold = CollapsibleTopBarScaffold(
          appBar: _buildAppBar(context),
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

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppBar(
      toolbarHeight: 56,
      titleSpacing: 8,
      title: ExpressiveSiteTabBar(controller: controller.tabController),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: IconButton(
            style: AppStyle.tonalIconButtonStyle(scheme),
            tooltip: "搜索",
            onPressed: controller.toSearch,
            icon: const Icon(Icons.search_rounded),
          ),
        ),
      ],
    );
  }

  Widget _buildBody() {
    return TabBarView(
      controller: controller.tabController,
      children: Sites.supportSites
          .map(
            (e) => HomeListView(
              e.id,
            ),
          )
          .toList(),
    );
  }
}
