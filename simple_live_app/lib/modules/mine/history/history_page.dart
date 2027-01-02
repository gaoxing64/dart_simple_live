import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/models/db/history.dart';
import 'package:simple_live_app/modules/mine/history/history_controller.dart';
import 'package:simple_live_app/modules/mine/history/history_date_group.dart';
import 'package:simple_live_app/routes/app_navigation.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/horizontal_edge_fade.dart';
import 'package:simple_live_app/widgets/net_image.dart';
import 'package:simple_live_app/widgets/page_grid_view.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/shadow_card.dart';
import 'package:simple_live_app/widgets/skeleton.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({
    this.firstRefresh = true,
    super.key,
  });

  final bool firstRefresh;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  static const double _kDateHeaderHeight = 44;
  static const double _kRecordItemExtent = 76;
  static const double _kItemMainAxisSpacing = 8;
  static const double _kItemCrossAxisSpacing = 12;
  static const double _kSectionSpacing = 16;
  static const double _kGridTopPadding = 8;

  late final HistoryController _controller;
  final ScrollController _jumpBarScrollController = ScrollController();
  final Map<String, GlobalKey> _chipKeys = <String, GlobalKey>{};

  List<HistoryDateGroup> _latestGroups = const <HistoryDateGroup>[];
  List<double> _latestOffsets = const <double>[];
  bool _isJumping = false;

  @override
  void initState() {
    super.initState();
    _controller = Get.find<HistoryController>();
    _controller.scrollController.addListener(_handleScroll);
  }

  @override
  void dispose() {
    _controller.scrollController.removeListener(_handleScroll);
    _jumpBarScrollController.dispose();
    super.dispose();
  }

  Future<bool> _confirmRemove() async {
    return await Utils.showAlertDialog('确定要删除此记录吗?', title: '删除记录');
  }

  void _handleScroll() {
    if (_isJumping || _latestGroups.isEmpty || !_controller.scrollController.hasClients) {
      return;
    }
    final index = resolveActiveHistoryGroupIndex(
      _controller.scrollController.offset,
      _latestOffsets,
    );
    if (index < 0 || index >= _latestGroups.length) {
      return;
    }
    final nextKey = _latestGroups[index].key;
    if (_controller.activeGroupKey.value != nextKey) {
      _controller.activeGroupKey.value = nextKey;
      _ensureChipVisible(nextKey);
    }
  }

  void _ensureChipVisible(String key) {
    final chipContext = _chipKeys[key]?.currentContext;
    if (chipContext == null || !mounted) {
      return;
    }
    Scrollable.ensureVisible(
      chipContext,
      alignment: 0.5,
      duration: context.motionDuration(const Duration(milliseconds: 180)),
      curve: Easing.emphasizedDecelerate,
    );
  }

  Future<void> _jumpToGroup(int index) async {
    if (index < 0 || index >= _latestGroups.length || index >= _latestOffsets.length) {
      return;
    }
    final group = _latestGroups[index];
    _controller.activeGroupKey.value = group.key;
    _ensureChipVisible(group.key);

    if (!_controller.scrollController.hasClients) {
      return;
    }
    final position = _controller.scrollController.position;
    final targetOffset = _latestOffsets[index].clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    final duration = context.motionDuration(const Duration(milliseconds: 280));

    _isJumping = true;
    try {
      if (duration == Duration.zero) {
        _controller.scrollController.jumpTo(targetOffset);
      } else {
        await _controller.scrollController.animateTo(
          targetOffset,
          duration: duration,
          curve: Easing.emphasizedDecelerate,
        );
      }
    } finally {
      _isJumping = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final rowCount = AppStyle.gridRowCount(
      MediaQuery.sizeOf(context).width,
      itemWidth: 500,
      minCount: 1,
    );

    return PrimaryScrollController(
      controller: _controller.scrollController,
      child: PrismPageScaffold(
        title: '观看记录',
        actions: [
          Obx(
            () => Padding(
              padding: const EdgeInsets.only(right: 4),
              child: TextButton.icon(
                onPressed: _controller.list.isEmpty ? null : _controller.clean,
                icon: const Icon(AppIcons.delete, size: 18),
                label: const Text('清空'),
              ),
            ),
          ),
        ],
        body: Obx(() {
          final groups = _controller.groupedHistories;
          _latestGroups = groups;
          _latestOffsets = computeHistorySectionOffsets(
            groups: groups,
            crossAxisCount: rowCount,
            itemExtent: _kRecordItemExtent,
            headerHeight: _kDateHeaderHeight,
            itemMainAxisSpacing: _kItemMainAxisSpacing,
            sectionSpacing: _kSectionSpacing,
            topPadding: _kGridTopPadding,
          );

          final validKeys = groups.map((g) => g.key).toSet();
          _chipKeys.removeWhere((key, _) => !validKeys.contains(key));
          for (final group in groups) {
            _chipKeys.putIfAbsent(group.key, GlobalKey.new);
          }

          final sections = groups
              .map<PageGridSection>(
                (group) => GridSection(
                  pinnedHeader: true,
                  header: _HistoryDateHeader(
                    group: group,
                    height: _kDateHeaderHeight,
                    onRemoveGroup: () => _controller.removeGroup(group),
                  ),
                  crossAxisCount: rowCount,
                  itemExtent: _kRecordItemExtent,
                  itemCount: group.count,
                  mainAxisSpacing: _kItemMainAxisSpacing,
                  crossAxisSpacing: _kItemCrossAxisSpacing,
                  itemBuilder: (ctx, i) => _HistoryRecordCard(
                    item: group.items[i],
                    granularity: group.granularity,
                    confirmRemove: _confirmRemove,
                    onRemove: _controller.removeItem,
                    isFirst: group.key == groups.first.key && i == 0,
                  ),
                ),
              )
              .toList(growable: false);

          return Column(
            children: [
              if (groups.length >= 2)
                Obx(() {
                  final currentActiveKey = _controller.activeGroupKey.value;
                  final effectiveActiveKey = validKeys.contains(currentActiveKey) ? currentActiveKey : groups.first.key;
                  return _HistoryDateJumpBar(
                    groups: groups,
                    activeKey: effectiveActiveKey,
                    chipKeys: _chipKeys,
                    scrollController: _jumpBarScrollController,
                    onSelect: _jumpToGroup,
                  );
                }),
              Expanded(
                child: PageGridView(
                  padding: EdgeInsets.fromLTRB(
                    12,
                    _kGridTopPadding,
                    12,
                    BottomPadding.of(context, minimum: 16),
                  ),
                  mainAxisSpacing: _kSectionSpacing,
                  crossAxisSpacing: _kItemCrossAxisSpacing,
                  pageController: _controller,
                  firstRefresh: widget.firstRefresh,
                  skeletonBuilder: (_, __) => const ListRowSkeleton(),
                  sections: sections,
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _HistoryDateJumpBar extends StatelessWidget {
  const _HistoryDateJumpBar({
    required this.groups,
    required this.activeKey,
    required this.chipKeys,
    required this.scrollController,
    required this.onSelect,
  });

  final List<HistoryDateGroup> groups;
  final String activeKey;
  final Map<String, GlobalKey> chipKeys;
  final ScrollController scrollController;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: SurfaceLevel.page.colorOf(scheme),
        border: Border(
          bottom: BorderSide(
            color: Divider.colorOf(context),
            width: 0.5,
          ),
        ),
      ),
      child: SizedBox(
        height: 44,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: HorizontalEdgeFade(
            fadeExtent: 12,
            child: ListView.separated(
              controller: scrollController,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              itemCount: groups.length,
              separatorBuilder: (_, __) => AppStyle.hGap8,
              itemBuilder: (context, index) {
                final group = groups[index];
                final selected = group.key == activeKey;
                return _HistoryDateChip(
                  key: chipKeys[group.key],
                  group: group,
                  selected: selected,
                  onTap: () => onSelect(index),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _HistoryDateChip extends StatelessWidget {
  const _HistoryDateChip({
    required this.group,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final HistoryDateGroup group;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final foreground = selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant;
    return PressSurface(
      fill: selected ? scheme.secondaryContainer : SurfaceLevel.card.colorOf(scheme),
      shape: AppShape.full,
      onPressed: () {
        AppHaptics.selection();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (group.isToday) ...[
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: scheme.primary,
                  shape: AppShape.circle,
                ),
                child: const SizedBox.square(dimension: 6),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              group.chipLabel,
              style: AppTextStyle.caption1.of(context, emphasized: selected).copyWith(
                    color: selected ? scheme.onSecondaryContainer : scheme.onSurface,
                  ),
            ),
            const SizedBox(width: 5),
            Text(
              group.count.humanizedCount(locale: 'zh_CN'),
              style: AppTextStyle.caption2.of(context, emphasized: true).copyWith(
                    color: foreground.withValues(alpha: 0.8),
                    fontFeatures: kTabularFigures,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryDateHeader extends StatelessWidget {
  const _HistoryDateHeader({
    required this.group,
    required this.height,
    required this.onRemoveGroup,
  });

  final HistoryDateGroup group;
  final double height;
  final VoidCallback onRemoveGroup;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final pageBg = SurfaceLevel.page.colorOf(scheme);
    return SizedBox(
      height: height,
      child: Row(
        children: [
          AppStyle.hGap4,
          Expanded(
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                ColoredBox(
                  color: Divider.colorOf(context),
                  child: const SizedBox(height: 0.5, width: double.infinity),
                ),
                ColoredBox(
                  color: pageBg,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (group.isToday) ...[
                          DecoratedBox(
                            decoration: ShapeDecoration(
                              color: scheme.primary,
                              shape: AppShape.circle,
                            ),
                            child: const SizedBox.square(dimension: 7),
                          ),
                          const SizedBox(width: 7),
                        ],
                        Text(
                          group.title,
                          style: AppTextStyle.subheadline.of(context, emphasized: true).copyWith(
                                color: group.isToday ? scheme.primary : scheme.onSurface,
                              ),
                        ),
                        if (group.subtitle != null) ...[
                          AppStyle.hGap8,
                          Flexible(
                            child: Text(
                              group.subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.caption1.of(context).copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                            ),
                          ),
                        ],
                        AppStyle.hGap8,
                        DecoratedBox(
                          decoration: ShapeDecoration(
                            color: group.isToday
                                ? scheme.primaryContainer.withValues(alpha: 0.75)
                                : scheme.surfaceContainerHighest,
                            shape: AppShape.full,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            child: Text(
                              '${group.count.humanizedCount(locale: 'zh_CN')} 条',
                              style: AppTextStyle.caption2.of(context, emphasized: true).copyWith(
                                    color: group.isToday ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                                    fontFeatures: kTabularFigures,
                                  ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          AppStyle.hGap4,
          IconButton(
            key: ValueKey('history-group-delete-${group.key}'),
            onPressed: onRemoveGroup,
            tooltip: '删除「${group.title}」的记录',
            style: ButtonStyle.from(
              foregroundColor: scheme.onSurfaceVariant,
              minimumSize: const Size.square(32),
              padding: EdgeInsets.zero,
              tapTargetSize: TapTargetSize.shrinkWrap,
            ),
            icon: const Icon(AppIcons.deleteSweep, size: 18),
          ),
        ],
      ),
    );
  }
}

/// 纯 Widgets 左滑删除记录卡片（彻底替代 `flutter_slidable`）。
class _HistoryRecordCard extends StatefulWidget {
  const _HistoryRecordCard({
    required this.item,
    required this.granularity,
    required this.confirmRemove,
    required this.onRemove,
    required this.isFirst,
  });

  final History item;
  final HistoryGroupGranularity granularity;
  final Future<bool> Function() confirmRemove;
  final Future<void> Function(History item) onRemove;
  final bool isFirst;

  @override
  State<_HistoryRecordCard> createState() => _HistoryRecordCardState();
}

class _HistoryRecordCardState extends State<_HistoryRecordCard> with SingleTickerProviderStateMixin {
  static const double _kActionWidth = 76;
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );

  @override
  void initState() {
    super.initState();
    if (widget.isFirst) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _previewSwipe());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _previewSwipe() async {
    if (!Get.isRegistered<LocalStorageService>()) {
      return;
    }
    if (LocalStorageService.instance.getValue(
      LocalStorageService.kHistorySwipeHintShown,
      false,
    )) {
      return;
    }

    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    await _controller.animateTo(1.0, curve: Easing.emphasizedDecelerate);
    await LocalStorageService.instance.setValue(
      LocalStorageService.kHistorySwipeHintShown,
      true,
    );
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    await _controller.animateTo(0.0, curve: Easing.standard);
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    final delta = -(details.primaryDelta ?? 0) / _kActionWidth;
    _controller.value = (_controller.value + delta).clamp(0.0, 1.0);
  }

  void _handleDragEnd(DragEndDetails details) {
    final vx = details.primaryVelocity ?? 0;
    final open = vx < -250 || (vx <= 250 && _controller.value > 0.45);
    _controller.animateTo(
      open ? 1.0 : 0.0,
      curve: Easing.emphasizedDecelerate,
    );
  }

  Future<void> _removeRecord() async {
    if (!await widget.confirmRemove()) {
      if (mounted) {
        await _controller.animateTo(0.0, curve: Easing.standard);
      }
      return;
    }
    await widget.onRemove(widget.item);
    if (mounted) {
      await _controller.animateTo(0.0, curve: Easing.standard);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return ClipRSuperellipse(
      borderRadius: AppRadius.md,
      child: Stack(
        children: [
          Positioned(
            top: 0,
            bottom: 0,
            right: 0,
            width: _kActionWidth,
            child: PressSurface(
              fill: scheme.errorContainer,
              shape: AppShape.none,
              onPressed: _removeRecord,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    AppIcons.delete,
                    size: 18,
                    color: scheme.onErrorContainer,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '删除',
                    style: AppTextStyle.caption2.of(context, emphasized: true).copyWith(color: scheme.onErrorContainer),
                  ),
                ],
              ),
            ),
          ),
          GestureDetector(
            onHorizontalDragUpdate: _handleDragUpdate,
            onHorizontalDragEnd: _handleDragEnd,
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, child) => Transform.translate(
                offset: Offset(-_controller.value * _kActionWidth, 0),
                child: child,
              ),
              child: _HistoryRecordCardBody(
                item: widget.item,
                granularity: widget.granularity,
                confirmRemove: widget.confirmRemove,
                onRemove: widget.onRemove,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryRecordCardBody extends StatelessWidget {
  const _HistoryRecordCardBody({
    required this.item,
    required this.granularity,
    required this.confirmRemove,
    required this.onRemove,
  });

  final History item;
  final HistoryGroupGranularity granularity;
  final Future<bool> Function() confirmRemove;
  final Future<void> Function(History item) onRemove;

  @override
  Widget build(BuildContext context) {
    final site = Sites.allSites[item.siteId];
    final scheme = context.colorScheme;

    Future<void> removeRecord() async {
      if (!await confirmRemove()) return;
      await onRemove(item);
    }

    return ShadowCard(
      radius: AppCorner.md,
      onTap: site == null
          ? null
          : () {
              AppNavigator.toLiveRoomDetail(site: site, roomId: item.roomId);
            },
      onLongPress: removeRecord,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            NetImage(
              item.face,
              width: 48,
              height: 48,
              borderRadius: 24,
            ),
            AppStyle.hGap12,
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.userName.orPlaceholder(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.subheadline.of(context, emphasized: true).copyWith(color: scheme.onSurface),
                  ),
                  AppStyle.vGap4,
                  Row(
                    children: [
                      if (site != null)
                        Image.asset(site.logo, width: 16, height: 16)
                      else
                        Icon(
                          AppIcons.liveTv,
                          size: 16,
                          color: scheme.onSurfaceVariant,
                        ),
                      AppStyle.hGap4,
                      Expanded(
                        child: Text(
                          site?.name ?? item.siteId.orPlaceholder(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.caption1.of(context).copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                      AppStyle.hGap8,
                      Text(
                        formatHistoryCardTime(item.updateTime, granularity),
                        style: AppTextStyle.caption1.of(context).copyWith(
                              color: scheme.onSurfaceVariant,
                              fontFeatures: kTabularFigures,
                            ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
