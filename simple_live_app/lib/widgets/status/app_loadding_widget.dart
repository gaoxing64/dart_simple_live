import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

/// 全局加载指示器（基于 `prism_ui` 原生三形状弹跳指示器 `ActivityIndicator.page()`）。
class AppLoaddingWidget extends StatelessWidget {
  const AppLoaddingWidget({
    super.key,
    this.label = '正在加载…',
    this.color,
  });

  /// 动效下方提示文案；传 `null` 或空串时仅显示三形状动效。
  final String? label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ActivityIndicator.page(color: color),
          if (label != null && label!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              label!,
              style: AppTextStyle.footnote.of(context).copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}
