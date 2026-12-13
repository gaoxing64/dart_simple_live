import 'package:livecore/livecore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/routes/app_navigation.dart';
import 'package:simple_live_app/widgets/group_badge.dart';
import 'package:simple_live_app/widgets/net_image.dart';
import 'package:simple_live_app/widgets/shadow_card.dart';

/// 封面区域高度。同一屏里所有卡片共用，保证行高一致。
const double _kCoverHeight = 110;

/// 封面右下角人气胶囊的尺寸。
const double _kChipVPadding = 3;
const double _kChipFontSize = 11;
const double _kChipLineHeight = 1.2;
const EdgeInsets _kChipPadding = EdgeInsets.symmetric(horizontal: 8, vertical: _kChipVPadding);

/// 封面右下角人气胶囊的底色：跟随主题的半透明色调表面。
Color _chipBackground(ColorScheme scheme) => scheme.surfaceContainerHighest.withValues(alpha: 0.78);

/// 房间卡片（首页 / 搜索 / 分类 / 关注页的卡面视图共用）。
class LiveRoomCard extends StatelessWidget {
  final Site site;
  final LiveRoomItem item;
  final Function()? onLongPress;

  /// 整卡点按；为空时进入直播间。
  final VoidCallback? onTap;

  /// 勾选态（多开播放的批量选择用）：卡面加强调色描边 + 光晕。
  final bool selected;

  /// 点主播名切换勾选，为 null 时主播名不可点。
  final VoidCallback? onToggleSelect;

  /// 没有封面时的圆形占位头像（关注页未开播的卡面用）。
  final String avatar;

  /// 该主播所属的分组名（关注页传入；首页 / 搜索 / 分类保持空表）。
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
    final scheme = Theme.of(context).colorScheme;
    final card = ShadowCard(
      radius: M3EShape.large,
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
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(M3EShape.large),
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
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    height: 1.3,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                _buildUserName(scheme),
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
      duration: M3EMotion.durationOf(context, M3EMotion.fast),
      curve: M3EMotion.emphasizedDecelerate,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(M3EShape.large + 2),
        border: Border.all(
          color: selected ? scheme.primary : Colors.transparent,
          width: 2,
        ),
        boxShadow: selected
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

  /// 主播名是选择态入口；进入选择态后由整卡点按切换勾选。
  Widget _buildUserName(ColorScheme scheme) {
    final label = Text(
      item.userName.orPlaceholder(),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        height: 1.35,
        fontSize: 12,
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

/// 封面区的圆形头像占位（未开播 / 无封面时）。
class _AvatarCover extends StatelessWidget {
  final String avatar;

  const _AvatarCover({required this.avatar});

  static const double _kAvatarSize = _kCoverHeight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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

/// 封面右下角的人气胶囊：**平台图标 + 在线人数**（M3E 全圆角胶囊 + 等宽数字）。
class _OnlineChip extends StatelessWidget {
  final Site site;
  final int online;
  const _OnlineChip({required this.site, required this.online});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: _kChipPadding,
      decoration: BoxDecoration(
        color: _chipBackground(scheme),
        borderRadius: M3EShape.radiusFull,
      ),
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
              style: TextStyle(
                fontSize: _kChipFontSize,
                height: _kChipLineHeight,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
                fontFeatures: kTabularFigures,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
