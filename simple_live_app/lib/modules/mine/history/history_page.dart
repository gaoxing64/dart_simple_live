import 'package:get/get.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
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
import 'package:simple_live_app/widgets/shadow_card.dart';
import 'package:simple_live_app/widgets/skeleton.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({
    this.firstRefresh = true,
    super.key,
  });

  /// 允许测试关闭首屏自动下拉刷新动画，直接渲染预置数据。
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
    return await Utils.showAlertDialog("确定要删除此记录吗?", title: "删除记录");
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
      duration: M3EMotion.durationOf(context, M3EMotion.fast),
      curve: M3EMotion.emphasizedDecelerate,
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
    final duration = M3EMotion.durationOf(context, M3EMotion.medium);

    _isJumping = true;
    try {
      if (duration == Duration.zero) {
        _controller.scrollController.jumpTo(targetOffset);
      } else {
        await _controller.scrollController.animateTo(
          targetOffset,
          duration: duration,
          curve: M3EMotion.emphasizedDecelerate,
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
      child: Scaffold(
        appBar: AppBar(
          title: const Text("观看记录"),
          actions: [
            Obx(
              () => Padding(
                padding: const EdgeInsets.only(right: 8),
                child: TextButton.icon(
                  onPressed: _controller.list.isEmpty ? null : _controller.clean,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text("清空"),
                ),
              ),
            ),
          ],
        ),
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
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          bottom: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.25),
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
    final scheme = Theme.of(context).colorScheme;
    final foreground = selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant;
    return AnimatedContainer(
      duration: M3EMotion.durationOf(context, M3EMotion.fast),
      curve: M3EMotion.emphasizedDecelerate,
      decoration: BoxDecoration(
        color: selected ? scheme.secondaryContainer : scheme.surfaceContainerLow,
        borderRadius: M3EShape.radiusFull,
        border: Border.all(
          color: selected ? Colors.transparent : scheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: M3EShape.radiusFull,
          onTap: () {
            M3EHaptics.selection();
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (group.isToday) ...[
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  group.chipLabel,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? scheme.onSecondaryContainer : scheme.onSurface,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  group.count.humanizedCount(locale: 'zh_CN'),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: foreground.withValues(alpha: 0.8),
                    fontFeatures: kTabularFigures,
                  ),
                ),
              ],
            ),
          ),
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
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: height,
      child: Row(
        children: [
          AppStyle.hGap4,
          Expanded(
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Container(
                  height: 1,
                  color: scheme.outlineVariant.withValues(alpha: 0.35),
                ),
                ColoredBox(
                  color: scheme.surface,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (group.isToday) ...[
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 7),
                        ],
                        Text(
                          group.title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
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
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                        AppStyle.hGap8,
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: group.isToday
                                ? scheme.primaryContainer.withValues(alpha: 0.75)
                                : scheme.surfaceContainerHighest,
                            borderRadius: M3EShape.radiusFull,
                          ),
                          child: Text(
                            '${group.count.humanizedCount(locale: 'zh_CN')} 条',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: group.isToday ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                              fontFeatures: kTabularFigures,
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
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            style: IconButton.styleFrom(
              foregroundColor: scheme.onSurfaceVariant,
              minimumSize: const Size.square(32),
              padding: EdgeInsets.zero,
            ),
            icon: const Icon(Icons.delete_sweep_outlined),
          ),
        ],
      ),
    );
  }
}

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
  late final SlidableController _slideController;

  @override
  void initState() {
    super.initState();
    _slideController = SlidableController(this);
    if (widget.isFirst) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _previewSwipe());
    }
  }

  @override
  void dispose() {
    _slideController.dispose();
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
    await _slideController.openEndActionPane(
      duration: const Duration(milliseconds: 400),
    );
    await LocalStorageService.instance.setValue(
      LocalStorageService.kHistorySwipeHintShown,
      true,
    );
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    await _slideController.close(duration: const Duration(milliseconds: 300));
  }

  Future<void> _removeRecord() async {
    if (!await widget.confirmRemove()) return;
    await widget.onRemove(widget.item);
    if (mounted) {
      await _slideController.close(duration: const Duration(milliseconds: 180));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Slidable(
      key: ValueKey(widget.item.id),
      controller: _slideController,
      endActionPane: ActionPane(
        extentRatio: 0.26,
        motion: const DrawerMotion(),
        children: [
          SlidableAction(
            onPressed: (_) => _removeRecord(),
            backgroundColor: scheme.errorContainer,
            foregroundColor: scheme.onErrorContainer,
            icon: Icons.delete_outline_rounded,
            label: '删除',
          ),
        ],
      ),
      child: _HistoryRecordCardBody(
        item: widget.item,
        granularity: widget.granularity,
        confirmRemove: widget.confirmRemove,
        onRemove: widget.onRemove,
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
    final scheme = Theme.of(context).colorScheme;

    Future<void> removeRecord() async {
      if (!await confirmRemove()) return;
      await onRemove(item);
    }

    return ShadowCard(
      radius: M3EShape.large,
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
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: scheme.onSurface,
                    ),
                  ),
                  AppStyle.vGap4,
                  Row(
                    children: [
                      if (site != null)
                        Image.asset(site.logo, width: 16, height: 16)
                      else
                        Icon(
                          Icons.live_tv_rounded,
                          size: 16,
                          color: scheme.onSurfaceVariant,
                        ),
                      AppStyle.hGap4,
                      Expanded(
                        child: Text(
                          site?.name ?? item.siteId.orPlaceholder(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      AppStyle.hGap8,
                      Text(
                        formatHistoryCardTime(item.updateTime, granularity),
                        style: TextStyle(
                          fontSize: 12,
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
