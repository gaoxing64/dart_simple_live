import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/base_controller.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';

/// 列表底部「加载更多失败」重试条。
class LoadMoreFailedBar extends StatelessWidget {
  final BasePageController pageController;

  const LoadMoreFailedBar({required this.pageController, super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: AppStyle.edgeInsetsV12,
      child: Center(
        child: FilledButton.icon(
          onPressed: () {
            AppHaptics.selection();
            pageController.retryLoadMore();
          },
          icon: const Icon(AppIcons.refresh, size: 16),
          label: Text(pageController.loadMoreFailedText),
        ),
      ),
    );
  }
}
