import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/widgets/net_image.dart';

const double _kTrailingSlotWidth = 48;

class FollowUserItem extends StatelessWidget {
  final FollowUser item;
  final Function()? onRemove;
  final Function()? onTap;
  final Function()? onLongPress;
  final bool playing;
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
    final scheme = context.colorScheme;
    final site = Sites.allSites[item.siteId]!;
    final row = PressSurface(
      fill: AppPalette.transparent,
      shape: AppShape.none,
      onPressed: onTap == null ? null : () => onTap!(),
      inert: onTap == null && onLongPress == null,
      child: ListRow(
        padding: AppStyle.edgeInsetsL16.copyWith(right: 4, top: 6, bottom: 6),
        leading: Obx(() => _buildFace()),
        title: Text.rich(
          TextSpan(
            text: item.displayName,
            style: AppTextStyle.subheadline.of(context, emphasized: true).copyWith(
                  color: scheme.onSurface,
                ),
            children: [
              WidgetSpan(
                alignment: ui.PlaceholderAlignment.middle,
                child: Obx(
                  () => Offstage(
                    offstage: item.liveStatus.value == 0,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: item.liveStatus.value == 2 ? scheme.primaryContainer : scheme.surfaceContainerHighest,
                          shape: AppShape.full,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          child: Text(
                            getStatus(item.liveStatus.value),
                            style: AppTextStyle.caption2.of(context, emphasized: true).copyWith(
                                  color:
                                      item.liveStatus.value == 2 ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                                ),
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
              style: AppTextStyle.caption1.of(context).copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            AppStyle.hGap8,
            Text(
              item.watchDuration ?? '00:00:00',
              style: AppTextStyle.caption1.of(context).copyWith(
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
              style: AppTextStyle.caption1.of(context).copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        trailing: _buildTrailing(context),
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

  Widget? _buildTrailing(BuildContext context) {
    final custom = trailing;
    if (custom != null) {
      return SizedBox(
        width: _kTrailingSlotWidth,
        child: Center(child: custom),
      );
    }
    if (playing) {
      return SizedBox(
        width: _kTrailingSlotWidth,
        child: Center(
          child: Icon(
            AppIcons.play,
            size: 20,
            color: context.colorScheme.primary,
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
          tooltip: '取消关注',
          onPressed: () {
            onRemove?.call();
          },
          icon: const Icon(Remix.dislike_line, size: 20),
        ),
      ),
    );
  }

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
      return '读取中';
    } else if (status == 1) {
      return '未开播';
    } else {
      return '直播中';
    }
  }
}
