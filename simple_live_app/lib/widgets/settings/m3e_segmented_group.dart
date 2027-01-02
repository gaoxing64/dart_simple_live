import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';

/// Prism 分组列表容器（取代旧 M3E 分段瓦片组，统一为 iOS Inset Grouped 连续圆角分组卡片）。
class M3ESegmentedGroup extends StatelessWidget {
  const M3ESegmentedGroup({
    required this.children,
    this.gap = 0,
    super.key,
  });

  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) {
      return const SizedBox.shrink();
    }
    final scheme = context.colorScheme;
    const level = SurfaceLevel.card;
    return SurfaceScope(
      level: level,
      child: Surface(
        color: level.colorOf(scheme),
        shape: AppShape.all(AppCorner.listGroup),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: Divider(
                    height: 1,
                    thickness: 0.5,
                  ),
                ),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// 统一的 Prism 加载失败重试按钮条。
class LoadMoreFailedBarWidget extends StatelessWidget {
  const LoadMoreFailedBarWidget({
    super.key,
    required this.label,
    required this.onRetry,
  });

  final String label;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: AppStyle.edgeInsetsV12,
      child: Center(
        child: FilledButton.icon(
          onPressed: () {
            AppHaptics.selection();
            onRetry();
          },
          icon: const Icon(AppIcons.refresh, size: 16),
          label: Text(label),
        ),
      ),
    );
  }
}
