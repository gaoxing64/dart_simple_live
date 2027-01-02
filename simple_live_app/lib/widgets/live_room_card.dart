import 'package:flutter/widgets.dart';
import 'package:livecore/livecore.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/routes/app_navigation.dart';
import 'package:simple_live_app/widgets/group_badge.dart';
import 'package:simple_live_app/widgets/net_image.dart';
import 'package:simple_live_app/widgets/shadow_card.dart';

const double _kCoverHeight = 110;
const double _kChipVPadding = 3;
const double _kChipFontSize = 11;
const double _kChipLineHeight = 1.2;
const EdgeInsets _kChipPadding = EdgeInsets.symmetric(horizontal: 8, vertical: _kChipVPadding);

Color _chipBackground(ColorScheme scheme) => scheme.surfaceContainerHighest.withValues(alpha: 0.82);

class LiveRoomCard extends StatelessWidget {
  final Site site;
  final LiveRoomItem item;
  final Function()? onLongPress;
  final VoidCallback? onTap;
  final bool selected;
  final VoidCallback? onToggleSelect;
  final String avatar;
  final List<String> groupNames;

  const LiveRoomCard(
    this.site,
    this.item, {
    super.key,
    this.onLongPress,
    this.onTap,
    this.selected = false,
    this.onToggleSelect,
    this.avatar = '',
    this.groupNames = const [],
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final card = ShadowCard(
      radius: AppCorner.md,
      onTap: onTap ??
          () {
            AppNavigator.toLiveRoomDetail(site: site, roomId: item.roomId);
          },
      onLongPress: onLongPress,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              ClipRSuperellipse(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppCorner.md),
                ),
                child: item.cover.isEmpty && avatar.isNotEmpty
                    ? _AvatarCover(avatar: avatar)
                    : NetImage(
                        item.cover,
                        fit: BoxFit.cover,
                        height: _kCoverHeight,
                        width: double.infinity,
                      ),
              ),
              if (groupNames.isNotEmpty)
                Positioned(
                  left: 6,
                  top: 6,
                  right: 6,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: IgnorePointer(
                      child: GroupBadge(names: groupNames),
                    ),
                  ),
                ),
              Positioned(
                right: 6,
                bottom: 6,
                child: _OnlineChip(site: site, online: item.online),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title.orPlaceholder('暂无标题'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.footnote
                      .of(context, emphasized: true)
                      .copyWith(height: 1.3, color: scheme.onSurface),
                ),
                const SizedBox(height: 2),
                _buildUserName(context, scheme),
              ],
            ),
          ),
        ],
      ),
    );

    if (onToggleSelect == null) {
      return card;
    }
    return AnimatedContainer(
      duration: context.motionDuration(const Duration(milliseconds: 180)),
      curve: Easing.emphasizedDecelerate,
      decoration: ShapeDecoration(
        shape: AppShape.all(AppCorner.md + 2).copyWith(
          side: BorderSide(
            color: selected ? scheme.primary : AppPalette.transparent,
            width: 2,
          ),
        ),
        shadows: selected
            ? [
                BoxShadow(
                  color: scheme.primary.withValues(alpha: 0.28),
                  blurRadius: 12,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      child: card,
    );
  }

  Widget _buildUserName(BuildContext context, ColorScheme scheme) {
    final label = Text(
      item.userName.orPlaceholder(),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyle.caption1.of(context).copyWith(
            height: 1.35,
            color: scheme.onSurfaceVariant,
          ),
    );
    final onToggle = onToggleSelect;
    if (onToggle == null) {
      return label;
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onToggle,
      child: SizedBox(width: double.infinity, child: label),
    );
  }
}

class _AvatarCover extends StatelessWidget {
  final String avatar;

  const _AvatarCover({required this.avatar});

  static const double _kAvatarSize = _kCoverHeight;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Container(
      key: const ValueKey('card-avatar-cover'),
      height: _kCoverHeight,
      width: double.infinity,
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: ColorFiltered(
        colorFilter: AppStyle.offlineDim,
        child: NetImage(
          avatar,
          width: _kAvatarSize,
          height: _kAvatarSize,
          borderRadius: _kAvatarSize / 2,
        ),
      ),
    );
  }
}

class _OnlineChip extends StatelessWidget {
  final Site site;
  final int online;
  const _OnlineChip({required this.site, required this.online});

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: _chipBackground(scheme),
        shape: AppShape.full,
      ),
      child: Padding(
        padding: _kChipPadding,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              site.iconData,
              size: 12,
              color: scheme.onSurfaceVariant,
            ),
            if (online > 0) ...[
              AppStyle.hGap4,
              Text(
                Utils.onlineToString(online),
                style: AppTextStyle.custom(
                  context,
                  size: _kChipFontSize,
                  leading: _kChipFontSize * _kChipLineHeight,
                  weight: FontWeight.w600,
                ).copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFeatures: kTabularFigures,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
