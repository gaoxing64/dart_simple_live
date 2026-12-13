import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';

/// 列表底部「已经没有更多」的提示条。
class PageEndBar extends StatelessWidget {
  const PageEndBar({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lineColor = scheme.outlineVariant.withValues(alpha: 0.5);
    return Padding(
      padding: AppStyle.edgeInsetsV12,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(width: 24, child: Divider(color: lineColor)),
          AppStyle.hGap12,
          Text(
            '没有更多了',
            style: TextStyle(
              fontSize: 12.5,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
          AppStyle.hGap12,
          SizedBox(width: 24, child: Divider(color: lineColor)),
        ],
      ),
    );
  }
}
