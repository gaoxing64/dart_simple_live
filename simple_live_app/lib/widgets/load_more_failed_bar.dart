import 'package:material_ui/material_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/base_controller.dart';

/// 列表底部「加载更多失败」重试条（M3E 胶囊按钮形态）。
class LoadMoreFailedBar extends StatelessWidget {
  final BasePageController pageController;

  const LoadMoreFailedBar({required this.pageController, super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: AppStyle.edgeInsetsV12,
      child: Center(
        child: FilledButton.tonalIcon(
          onPressed: pageController.retryLoadMore,
          icon: const Icon(Remix.refresh_line, size: 16),
          label: Text(pageController.loadMoreFailedText),
        ),
      ),
    );
  }
}
