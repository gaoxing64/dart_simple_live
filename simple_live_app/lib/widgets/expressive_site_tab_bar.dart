import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/sites.dart';

/// Material 3 Expressive 平台切换胶囊栏。
///
/// 统一用于首页、分类页与按平台搜索页：
/// - 选中态使用 `secondaryContainer` 胶囊指示器与加粗文字，无传统底部分割线；
/// - 外层包裹左右边缘渐隐 `ShaderMask`，在窄屏下自然提示横向可滚动；
/// - 点击切台提供轻触觉反馈。
class ExpressiveSiteTabBar extends StatelessWidget implements PreferredSizeWidget {
  const ExpressiveSiteTabBar({
    required this.controller,
    this.sites,
    this.height = 44,
    super.key,
  });

  final TabController controller;
  final List<Site>? sites;
  final double height;

  @override
  Size get preferredSize => Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final list = sites ?? Sites.supportSites;
    return SizedBox(
      height: height,
      child: ShaderMask(
        shaderCallback: (rect) {
          return const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              Colors.transparent,
              Colors.white,
              Colors.white,
              Colors.transparent,
            ],
            stops: [0.0, 0.03, 0.97, 1.0],
          ).createShader(rect);
        },
        blendMode: BlendMode.dstIn,
        child: TabBar(
          controller: controller,
          isScrollable: true,
          tabAlignment: TabAlignment.center,
          dividerColor: Colors.transparent,
          splashBorderRadius: M3EShape.radiusFull,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          labelPadding: const EdgeInsets.symmetric(horizontal: 14),
          indicatorSize: TabBarIndicatorSize.tab,
          indicator: BoxDecoration(
            color: scheme.secondaryContainer,
            borderRadius: M3EShape.radiusFull,
          ),
          labelColor: scheme.onSecondaryContainer,
          unselectedLabelColor: scheme.onSurfaceVariant,
          labelStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          unselectedLabelStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
          onTap: (_) => M3EHaptics.selection(),
          tabs: list
              .map(
                (site) => Tab(
                  height: height - 8,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(
                        site.logo,
                        width: 20,
                        height: 20,
                      ),
                      AppStyle.hGap8,
                      Text(
                        site.name,
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
        ),
      ),
    );
  }
}
