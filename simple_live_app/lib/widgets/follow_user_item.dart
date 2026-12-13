import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/widgets/net_image.dart';
import 'dart:ui' as ui;

/// 行尾动作区的**固定槽宽**。
///
/// 三种形态（在播指示 / 加入多开 / 取消关注）必须共用同一个槽并居中，否则
/// `ListTile` 只对齐**右边缘**、图标中心会跟着各自内容宽度漂：在播指示原本是
/// `SizedBox(width: 64)` 居中（中心距右 32px），两颗 `IconButton` 是 48 宽
/// （中心距右 24px）——混在一列里就是 8px 的锯齿。
///
/// 48 是 `IconButton` 的默认最小尺寸，取它可以让按钮**原样**落进槽里不额外留白，
/// 同时把在播指示也收进同一列。
const double _kTrailingSlotWidth = 48;

/// MaterialIcons 中 `play_arrow` 字形的墨迹水平中心（24px 坐标系）。
const double _kPlayArrowInkCenterX = 13.50;

/// 同上，`playlist_add` 的墨迹水平中心。
const double _kPlaylistAddInkCenterX = 12.49;

/// `play_arrow` 与 `playlist_add` 同列对齐时的水平光学补偿（约 -1.01px）。
const Offset _kPlayArrowOpticalNudge = Offset(
  _kPlaylistAddInkCenterX - _kPlayArrowInkCenterX,
  0,
);

class FollowUserItem extends StatelessWidget {
  final FollowUser item;
  final Function()? onRemove;
  final Function()? onTap;
  final Function()? onLongPress;
  final bool playing;

  /// 自定义右侧动作区。为 null 时默认渲染（[playing] 时显示在播图标，否则显示取消关注按钮）。
  /// 渲染结果统一收进 [_kTrailingSlotWidth] 宽的槽内居中以保持列对齐。
  final Widget? trailing;

  const FollowUserItem({
    required this.item,
    this.onRemove,
    this.onTap,
    this.onLongPress,
    this.playing = false,
    this.trailing,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    var site = Sites.allSites[item.siteId]!;
    return ListTile(
      contentPadding: AppStyle.edgeInsetsL16.copyWith(right: 4),
      titleAlignment: ListTileTitleAlignment.center,
      leading: Obx(() => _buildFace()),
      title: Text.rich(
        TextSpan(
          text: item.displayName,
          children: [
            WidgetSpan(
              alignment: ui.PlaceholderAlignment.middle,
              child: Obx(
                () => Offstage(
                  offstage: item.liveStatus.value == 0,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: item.liveStatus.value == 2 ? scheme.primaryContainer : scheme.surfaceContainerHighest,
                        borderRadius: M3EShape.radiusFull,
                      ),
                      child: Text(
                        getStatus(item.liveStatus.value),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: item.liveStatus.value == 2 ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      subtitle: Wrap(
        runSpacing: 1.0,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Image.asset(
            site.logo,
            width: 16,
            height: 16,
          ),
          AppStyle.hGap4,
          Text(
            site.name,
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurfaceVariant,
            ),
          ),
          AppStyle.hGap8,
          Text(
            item.watchDuration ?? "00:00:00",
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurfaceVariant,
              fontFeatures: kTabularFigures,
            ),
          ),
          AppStyle.hGap8,
          Text(
            () {
              if (!Get.isRegistered<FollowService>()) {
                return '全部';
              }
              final names = FollowService.instance.userTagNamesOf(item.id);
              if (names.isEmpty) return '全部';
              final joined = names.join(' · ');
              return joined.length > 8 ? '${joined.substring(0, 8)}...' : joined;
            }(),
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
      trailing: _buildTrailing(),
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }

  /// 行尾动作区。三种形态一律收进同一个固定宽度的槽并居中。
  ///
  /// WHY 必须收进槽：`ListTile` 只把 trailing 的**右边缘**贴齐，图标中心则随内容
  /// 宽度漂——在播指示是 64 宽的居中盒（中心距右 32），IconButton 是 48 宽
  /// （中心距右 24），两者混在一列里就是 8px 的锯齿。同一份列表里这三种形态会同时
  /// 出现（正在播的那行是在播指示，其余是按钮），所以必须统一。
  Widget? _buildTrailing() {
    final custom = trailing;
    if (custom != null) {
      return SizedBox(
        width: _kTrailingSlotWidth,
        child: Center(child: custom),
      );
    }
    if (playing) {
      // 盒子居中之后，再把三角按字形重心补回那 1px（见 [_kPlayArrowOpticalNudge]）。
      // 这层不能是 const：`Transform.translate` 没有 const 构造。
      return SizedBox(
        width: _kTrailingSlotWidth,
        child: Center(
          child: Transform.translate(
            offset: _kPlayArrowOpticalNudge,
            child: const Icon(Icons.play_arrow),
          ),
        ),
      );
    }
    if (onRemove == null) {
      return null;
    }
    return SizedBox(
      width: _kTrailingSlotWidth,
      child: Center(
        child: IconButton(
          tooltip: "取消关注",
          onPressed: () {
            onRemove?.call();
          },
          icon: const Icon(Remix.dislike_line),
        ),
      ),
    );
  }

  /// 头像。
  ///
  /// 只有明确在播（`liveStatus == 2`）才不上蒙版；读取中（0）也先按未开播压暗，
  /// 与网格样式「没有封面就压暗」的判据一致，避免状态回来时先亮后暗地闪一下。
  /// 注意 `liveStatus` 是 Rx，调用方必须包在 `Obx` 里。
  Widget _buildFace() {
    final face = NetImage(
      item.face,
      width: 48,
      height: 48,
      borderRadius: 24,
    );
    if (item.liveStatus.value == 2) {
      return face;
    }
    return ColorFiltered(
      colorFilter: AppStyle.offlineDim,
      child: face,
    );
  }

  String getStatus(int status) {
    if (status == 0) {
      return "读取中";
    } else if (status == 1) {
      return "未开播";
    } else {
      return "直播中";
    }
  }
}
