import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/models/db/history.dart';
import 'package:simple_live_app/modules/follow_user/follow_info_setting/follow_info_controller.dart';
import 'package:simple_live_app/modules/follow_user/follow_info_setting/follow_profile_header.dart';
import 'package:simple_live_app/modules/follow_user/follow_info_setting/watch_heatmap.dart';
import 'package:simple_live_app/modules/follow_user/follow_info_setting/watch_year_selector.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/filter_button.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/settings/settings_switch.dart';

class FollowInfoPage extends GetView<FollowInfoController> {
  const FollowInfoPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PrismPageScaffold(
      title: '主播详情',
      actions: [
        Obx(() {
          if (!controller.isFollowed.value) {
            return const SizedBox.shrink();
          }
          return controller.pageLoadding.value
              ? const IconButton(
                  tooltip: '刷新中',
                  onPressed: null,
                  icon: ActivityIndicator(size: 18),
                )
              : IconButton(
                  tooltip: '刷新主播信息',
                  onPressed: controller.refreshData,
                  icon: const Icon(AppIcons.refresh, size: 20),
                );
        }),
        const SizedBox(width: 8),
      ],
      body: Obx(() {
        final follow = controller.followUser.value;
        if (follow == null) {
          return const Center(child: Text('未找到主播信息'));
        }
        final site = Sites.allSites[follow.siteId];
        if (site == null) {
          return const Center(child: Text('暂不支持此平台'));
        }
        return LayoutBuilder(
          builder: (context, constraints) {
            final horizontal = constraints.maxWidth < 600 ? 12.0 : 24.0;
            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.only(
                top: 16,
                bottom: BottomPadding.of(context, minimum: 20),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: horizontal),
                        child: FollowProfileHeader(
                          follow: follow,
                          site: site,
                          isFollowed: controller.isFollowed.value,
                        ),
                      ),
                      AppStyle.vGap12,
                      if (controller.isFollowed.value) ...[
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: horizontal),
                          child: _WatchStatsCard(
                            controller: controller,
                            follow: follow,
                          ),
                        ),
                        AppStyle.vGap12,
                      ],
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: horizontal),
                        child: controller.isFollowed.value
                            ? _FollowSettingsCard(controller: controller)
                            : const _UnfollowedNoticeCard(),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      }),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget? trailing;
  final Widget child;

  const _SectionCard({
    required this.icon,
    required this.title,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Container(
      padding: AppStyle.edgeInsetsA16,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppCorner.lg),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: scheme.primary),
              AppStyle.hGap8,
              Expanded(
                child: Text(
                  title,
                  style: AppTextStyle.headline.of(context),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          AppStyle.vGap12,
          child,
        ],
      ),
    );
  }
}

class _WatchStatsCard extends StatelessWidget {
  final FollowInfoController controller;
  final FollowUser follow;

  const _WatchStatsCard({required this.controller, required this.follow});

  @override
  Widget build(BuildContext context) {
    final History? history = controller.watchHistory.value;
    final year = controller.selectedWatchYear.value;
    final daily = history?.dailyWatchSeconds ?? const <String, int>{};
    final yearPrefix = '$year-';
    final yearDays = daily.entries.where((entry) => entry.key.startsWith(yearPrefix) && entry.value > 0);
    final yearSeconds = yearDays.fold<int>(0, (total, entry) => total + entry.value);
    final totalSeconds = history?.duration.inSeconds ?? follow.watchDurationSec;
    final recent = daily.entries.where((entry) => entry.value > 0).toList()..sort((a, b) => b.key.compareTo(a.key));

    return _SectionCard(
      icon: Remix.bar_chart_box_line,
      title: '观看历史',
      trailing: WatchYearSelector(
        years: controller.watchYears,
        value: year,
        onChanged: (value) => controller.selectedWatchYear.value = value,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: _StatItem(label: '累计观看', value: formatWatchSeconds(totalSeconds))),
              Expanded(child: _StatItem(label: '$year 年观看', value: formatWatchSeconds(yearSeconds))),
              Expanded(
                child: _StatItem(
                  label: '$year 年观看天数',
                  value: '${yearDays.length.humanizedCount(locale: 'zh_CN')} 天',
                ),
              ),
            ],
          ),
          AppStyle.vGap24,
          WatchHeatmap(year: year, dailyWatchSeconds: daily),
          AppStyle.vGap12,
          Text(
            '每日统计自支持此功能的版本开始记录，升级前的累计时长不会回填到具体日期。',
            style: AppTextStyle.footnote.of(context).copyWith(
                  color: context.colorScheme.onSurfaceVariant,
                ),
          ),
          AppStyle.vGap12,
          Container(height: 0.5, color: context.colorScheme.outlineVariant),
          AppStyle.vGap12,
          Text('最近观看', style: AppTextStyle.subheadline.of(context, emphasized: true)),
          AppStyle.vGap8,
          if (recent.isEmpty)
            Text(
              '还没有每日观看记录',
              style: TextStyle(color: context.colorScheme.onSurfaceVariant),
            )
          else
            for (final entry in recent.take(5)) _RecentWatchRow(entry: entry),
        ],
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final String label;
  final String value;

  const _StatItem({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: AppTextStyle.headline.of(context).copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: kTabularFigures,
                ),
          ),
        ),
        AppStyle.vGap4,
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.footnote.of(context).copyWith(
                color: context.colorScheme.onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}

class _RecentWatchRow extends StatelessWidget {
  final MapEntry<String, int> entry;

  const _RecentWatchRow({required this.entry});

  @override
  Widget build(BuildContext context) {
    final date = DateTime.tryParse(entry.key);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(Remix.calendar_check_line, size: 18, color: context.colorScheme.primary),
          AppStyle.hGap8,
          Expanded(
            child: Text(
              date == null ? entry.key : date.formattedDate(),
            ),
          ),
          Text(
            formatWatchSeconds(entry.value),
            style: const TextStyle(fontFeatures: kTabularFigures),
          ),
        ],
      ),
    );
  }
}

class _UnfollowedNoticeCard extends StatelessWidget {
  const _UnfollowedNoticeCard();

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      icon: Remix.information_line,
      title: '尚未关注',
      child: Text(
        '关注该主播后，才能设置分组、备注，并在主播迁移平台时保留观看记录。',
        style: AppTextStyle.body.of(context).copyWith(
              color: context.colorScheme.onSurfaceVariant,
            ),
      ),
    );
  }
}

class _FollowSettingsCard extends StatelessWidget {
  final FollowInfoController controller;

  const _FollowSettingsCard({required this.controller});

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      icon: Remix.settings_3_line,
      title: '关注设置',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('所属分组', style: AppTextStyle.body.of(context, emphasized: true)),
          AppStyle.vGap8,
          Obx(() {
            final items = controller.tagOptions;
            if (items.isEmpty) {
              return const Text('还没有分组，可先在「关注设置 → 分组管理」中新建');
            }
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final tag in items)
                  FilterButton(
                    text: tag.tag,
                    selected: controller.checkedTags.contains(tag.tag),
                    onTap: () => controller.toggleTag(tag.tag),
                  ),
              ],
            );
          }),
          AppStyle.vGap12,
          Obx(
            () => PressSurface(
              fill: AppPalette.transparent,
              shape: AppShape.none,
              onPressed: () => _showRemarkDialog(context),
              child: ListRow(
                title: const Text('备注'),
                subtitle: Text(
                  controller.followUser.value?.remark?.isNotEmpty == true
                      ? controller.followUser.value!.remark!
                      : '未设置',
                ),
                padding: EdgeInsets.zero,
                trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
              ),
            ),
          ),
          Obx(() {
            final current = controller.followUser.value;
            final hasRemark = current?.remark?.isNotEmpty == true;
            return SettingsSwitch(
              key: const ValueKey('show-remark-as-name'),
              value: current?.showRemarkAsName ?? true,
              title: '显示为昵称',
              subtitle: hasRemark ? '使用备注替换主播原名' : '未设置备注时仍显示主播原名',
              onChanged: controller.setShowRemarkAsName,
            );
          }),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Container(height: 0.5, color: context.colorScheme.outlineVariant),
          ),
          Text('平台迁移', style: AppTextStyle.body.of(context, emphasized: true)),
          AppStyle.vGap4,
          Text(
            '主播更换平台或房间号时，保留关注、分组和观看记录。',
            style: AppTextStyle.footnote.of(context).copyWith(
                  color: context.colorScheme.onSurfaceVariant,
                ),
          ),
          AppStyle.vGap12,
          TextField(
            controller: controller.migrationUrlController,
            keyboardType: TextInputType.url,
            autofillHints: const [AutofillHints.url],
            textInputAction: TextInputAction.go,
            autocorrect: false,
            decoration: const InputDecoration(
              hintText: '粘贴新平台的直播间链接',
            ),
            onSubmitted: (_) => controller.parseAndMigrate(),
          ),
          AppStyle.vGap8,
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              TextButton(
                onPressed: controller.pasteFromClipboard,
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Remix.clipboard_line, size: 16),
                    SizedBox(width: 6),
                    Text('粘贴链接'),
                  ],
                ),
              ),
              FilledButton(
                onPressed: controller.parseAndMigrate,
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Remix.arrow_right_line, size: 16),
                    SizedBox(width: 6),
                    Text('解析并迁移'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showRemarkDialog(BuildContext context) {
    FocusManager.instance.primaryFocus?.unfocus();
    final textController = TextEditingController(text: controller.followUser.value?.remark);
    showFloatingDialog<void>(
      context: context,
      child: Builder(
        builder: (dialogContext) => AlertDialog(
          title: '修改备注',
          hasFields: true,
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () {
                controller.updateRemark(textController.text.trim());
                Navigator.of(dialogContext).pop();
              },
              child: const Text('确定'),
            ),
          ],
          child: TextField(
            controller: textController,
            textInputAction: TextInputAction.done,
            autocorrect: false,
            decoration: const InputDecoration(hintText: '请输入备注名'),
            autofocus: true,
            onSubmitted: (value) {
              controller.updateRemark(value.trim());
              Navigator.of(dialogContext).pop();
            },
          ),
        ),
      ),
    ).whenComplete(textController.dispose);
  }
}
