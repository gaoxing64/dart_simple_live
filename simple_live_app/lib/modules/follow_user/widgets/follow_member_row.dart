import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/common/duration_2_str_utils.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/widgets/group_badge.dart';
import 'package:simple_live_app/widgets/net_image.dart';

class FollowMemberRow extends StatelessWidget {
  final FollowUser item;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onRemove;
  final bool draggable;
  final bool selected;
  final VoidCallback? onToggleSelect;
  final List<String> groupNames;

  const FollowMemberRow({
    required this.item,
    this.onTap,
    this.onLongPress,
    this.onRemove,
    this.draggable = false,
    this.selected = false,
    this.onToggleSelect,
    this.groupNames = const [],
    super.key,
  });

  static const double faceSize = 48;
  static const double rowExtent = 80;
  static const double _kBadgeMaxWidth = 96;

  static String displayName(FollowUser item) => item.displayName;

  static String durationMeta(Site site, FollowUser item) {
    final duration = watchDurationText(item.watchDurationSec);
    return duration.isEmpty ? site.name : '${site.name} · $duration';
  }

  bool get _isLive => item.liveStatus.value == 2;

  Widget _buildAvatar(BuildContext context) {
    final scheme = context.colorScheme;
    final face = NetImage(
      item.face,
      width: faceSize,
      height: faceSize,
      borderRadius: faceSize / 2,
    );
    Widget core = AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: _isLive
          ? KeyedSubtree(key: const ValueKey('live'), child: face)
          : KeyedSubtree(
              key: const ValueKey('offline'),
              child: ColorFiltered(colorFilter: AppStyle.offlineDim, child: face),
            ),
    );
    if (selected) {
      core = DecoratedBox(
        decoration: ShapeDecoration(
          shape: AppShape.circle,
          color: scheme.primary,
        ),
        child: SizedBox.square(
          dimension: faceSize,
          child: Center(
            child: GlyphIcon(
              Glyphs.check,
              color: scheme.onPrimary,
              size: 22,
            ),
          ),
        ),
      );
    }
    if (onToggleSelect != null) {
      core = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onToggleSelect,
        child: core,
      );
    }
    return core;
  }

  Widget _buildAvatarWithDrag(BuildContext context) {
    final avatar = _buildAvatar(context);
    if (!draggable) {
      return avatar;
    }
    return LongPressDraggable<FollowUser>(
      data: item,
      feedback: _DragFeedback(item: item),
      childWhenDragging: Opacity(opacity: 0.35, child: avatar),
      child: avatar,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final site = Sites.allSites[item.siteId]!;
    final row = PressSurface(
      fill: selected ? scheme.secondaryContainer.withValues(alpha: 0.45) : AppPalette.transparent,
      shape: AppShape.md,
      onPressed: onTap,
      inert: onTap == null && onLongPress == null,
      clipsChild: true,
      child: Center(
        child: Padding(
          padding: AppStyle.edgeInsetsL16.copyWith(right: 4),
          child: Row(
            children: [
              _buildAvatarWithDrag(context),
              AppStyle.hGap12,
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            displayName(item),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.subheadline.of(context).copyWith(
                                  color: scheme.onSurface,
                                ),
                          ),
                        ),
                        if (groupNames.isNotEmpty) ...[
                          AppStyle.hGap8,
                          IgnorePointer(
                            child: GroupBadge(
                              names: groupNames,
                              maxWidth: _kBadgeMaxWidth,
                            ),
                          ),
                        ],
                      ],
                    ),
                    AppStyle.vGap4,
                    Row(
                      children: [
                        Image.asset(site.logo, width: 16),
                        AppStyle.hGap4,
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            layoutBuilder: (currentChild, previousChildren) => Stack(
                              alignment: Alignment.centerLeft,
                              children: [
                                ...previousChildren,
                                if (currentChild != null) currentChild,
                              ],
                            ),
                            child: Text(
                              _isLive && item.title.value.isNotEmpty ? item.title.value : durationMeta(site, item),
                              key: ValueKey((_isLive, item.title.value)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.caption1.of(context).copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (onRemove != null)
                IconButton(
                  tooltip: '取消关注',
                  onPressed: onRemove,
                  icon: const Icon(Remix.dislike_line, size: 20),
                ),
            ],
          ),
        ),
      ),
    );
    if (onLongPress == null) {
      return row;
    }
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onLongPress: () {
        AppHaptics.medium();
        onLongPress!();
      },
      onSecondaryTap: () => onLongPress!(),
      child: row,
    );
  }
}

class _DragFeedback extends StatelessWidget {
  final FollowUser item;
  const _DragFeedback({required this.item});

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: SurfaceLevel.floatingOf(scheme).colorOf(scheme),
        shape: AppShape.full.copyWith(
          side: BorderSide(color: scheme.primary, width: 1.5),
        ),
        shadows: menuShadows(scheme),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            NetImage(item.face, width: 32, height: 32, borderRadius: 16),
            AppStyle.hGap8,
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                FollowMemberRow.displayName(item),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.footnote.of(context).copyWith(
                      color: scheme.onSurface,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
