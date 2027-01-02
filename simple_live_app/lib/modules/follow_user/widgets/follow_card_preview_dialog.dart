import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/widgets/net_image.dart';

/// 显式打开关注主播预览卡片（使用 `prism_ui` 原生弹性弹窗过渡）。
Future<void> showFollowCardPreviewDialog({
  BuildContext? context,
  required FollowUser item,
  required List<String> groupNames,
  required VoidCallback onSetGroup,
  required VoidCallback onViewDetail,
  required VoidCallback onRemove,
}) {
  final ctx = context ?? AppRouter.context;
  return showFloatingDialog<void>(
    context: ctx,
    child: FollowCardPreviewDialog(
      item: item,
      groupNames: groupNames,
      onSetGroup: onSetGroup,
      onViewDetail: onViewDetail,
      onRemove: onRemove,
    ),
  );
}

class FollowCardPreviewDialog extends StatelessWidget {
  final FollowUser item;
  final List<String> groupNames;
  final VoidCallback onSetGroup;
  final VoidCallback onViewDetail;
  final VoidCallback onRemove;

  const FollowCardPreviewDialog({
    super.key,
    required this.item,
    this.groupNames = const [],
    required this.onSetGroup,
    required this.onViewDetail,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final site = Sites.allSites[item.siteId];
    final cover = item.cover.value;
    final title = item.title.value.trim();
    final isLive = item.liveStatus.value == 2;
    final tags = [
      for (final tag in groupNames)
        if (tag.trim().isNotEmpty) tag.trim(),
    ];
    final displayTags = tags.isEmpty ? const ['未分组'] : tags;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final preferredWidth = screenWidth * 0.62;
    final maxWidth = screenWidth >= 700 ? preferredWidth.clamp(520.0, 760.0).toDouble() : screenWidth - 48;
    final glass = LiquidGlassScope.of(context);

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRSuperellipse(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppCorner.xl),
          ),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: cover.isNotEmpty
                ? NetImage(cover, fit: BoxFit.cover)
                : ColoredBox(
                    color: scheme.surfaceContainerHighest,
                    child: Center(
                      child: NetImage(
                        item.face,
                        width: 88,
                        height: 88,
                        borderRadius: 44,
                      ),
                    ),
                  ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title.isEmpty ? '未开播' : title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.headline.of(context).copyWith(
                      height: 1.35,
                      color: scheme.onSurface,
                    ),
              ),
              AppStyle.vGap4,
              Wrap(
                key: const ValueKey('preview-meta-row'),
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (site != null) Image.asset(site.logo, width: 16, height: 16),
                  Text(
                    site?.name ?? item.siteId,
                    style: AppTextStyle.caption1.of(context).copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: (isLive ? scheme.primary : scheme.onSurfaceVariant).withValues(alpha: 0.12),
                      shape: AppShape.full,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      child: Text(
                        isLive ? '直播中' : '未开播',
                        style: AppTextStyle.caption1.of(context).copyWith(
                              color: isLive ? scheme.primary : scheme.onSurfaceVariant,
                            ),
                      ),
                    ),
                  ),
                  for (final tag in displayTags)
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        color: scheme.surfaceContainerHighest.withValues(alpha: 0.65),
                        shape: AppShape.sm,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        child: Text(
                          tag,
                          style: AppTextStyle.caption2.of(context, emphasized: true).copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                    ),
                ],
              ),
              AppStyle.vGap4,
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.footnote.of(context).copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                  IconButton(
                    tooltip: '设置分组',
                    onPressed: () {
                      Navigator.of(context).pop();
                      onSetGroup();
                    },
                    icon: const Icon(Remix.price_tag_3_line, size: 20),
                  ),
                  IconButton(
                    tooltip: '取消关注',
                    onPressed: () {
                      Navigator.of(context).pop();
                      onRemove();
                    },
                    icon: const Icon(Remix.dislike_line, size: 20),
                  ),
                  IconButton(
                    tooltip: '查看详情',
                    onPressed: () {
                      Navigator.of(context).pop();
                      onViewDetail();
                    },
                    icon: const Icon(Remix.information_line, size: 20),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );

    final card = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Surface(
        key: const ValueKey('follow-preview-card'),
        color: glass ? AppPalette.transparent : SurfaceLevel.floatingOf(scheme).colorOf(scheme),
        shape: AppShape.xl,
        clipBehavior: Clip.antiAlias,
        child: content,
      ),
    );

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: glass
            ? LiquidGlass(
                style: LiquidGlassStyle.menu(scheme),
                borderRadius: AppRadius.xl,
                shadows: menuShadows(scheme),
                child: card,
              )
            : DecoratedBox(
                decoration: ShapeDecoration(
                  shape: AppShape.xl,
                  shadows: menuShadows(scheme),
                ),
                child: card,
              ),
      ),
    );
  }
}
