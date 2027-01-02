import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';

/// 列表底部「已经没有更多」的提示条。
class PageEndBar extends StatelessWidget {
  const PageEndBar({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Padding(
      padding: AppStyle.edgeInsetsV12,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(width: 24, child: Divider(height: 1, thickness: 0.5)),
          AppStyle.hGap12,
          Text(
            '没有更多了',
            style: AppTextStyle.caption1.of(context).copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                ),
          ),
          AppStyle.hGap12,
          const SizedBox(width: 24, child: Divider(height: 1, thickness: 0.5)),
        ],
      ),
    );
  }
}
