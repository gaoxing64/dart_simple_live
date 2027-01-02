import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_views.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';
import 'package:simple_live_app/modules/live_room/player/player_layout.dart';
import 'package:simple_live_app/modules/live_room/player/player_layout_editor_session.dart';
import 'package:simple_live_app/modules/live_room/player/player_osd_frame.dart';
import 'package:simple_live_app/services/playback/system_playback_hud.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/horizontal_edge_fade.dart';
import 'player_layout_drag.dart';

class PlayerLayoutSettingsPage extends StatelessWidget {
  const PlayerLayoutSettingsPage({super.key, this.host = PlayerHost.windowed});
  final PlayerHost host;
  @override
  Widget build(BuildContext context) => PlayerLayoutWorkbench(host: host);
}

class PlayerLayoutWorkbench extends StatefulWidget {
  const PlayerLayoutWorkbench(
      {super.key, required this.host, this.liveBounds, this.liveItems, this.liveTarget, this.tileIndex});
  final PlayerHost host;
  final Rect? Function()? liveBounds;
  final OsdItemBuilder? liveItems;
  final LiveRoomController? liveTarget;
  final int? tileIndex;
  @override
  State<PlayerLayoutWorkbench> createState() => _WorkbenchState();
}

class _WorkbenchState extends State<PlayerLayoutWorkbench> with WidgetsBindingObserver {
  late final editor = PlayerLayoutEditorSession(AppSettingsController.instance.playerLayoutSnapshot, widget.host,
      touch: !AppSettingsController.isDesktop,
      canSmallWindow: AppSettingsController.isDesktop || Platform.isAndroid,
      hiddenActions: SystemPlaybackHud.hostOwnedActions);
  PlayerActionId? selected;
  PlayerLayoutSlot? focused;
  bool saving = false, collapsed = false, dragging = false;
  bool draggingPlaced = false;
  String? error;
  final _toolsKey = GlobalKey();
  Worker? _liveSync;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final target = widget.liveTarget;
    if (target != null) {
      _liveSync = everAll(
        [target.isVertical, target.detail, target.currentQualityInfo, target.currentLineInfo],
        (_) {
          if (mounted) setState(() {});
        },
      );
    }
  }

  void select(PlayerActionId id, PlayerLayoutSlot slot) {
    setState(() {
      selected = id;
      focused = slot;
      collapsed = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final node = _toolsKey.currentContext;
      if (node != null) {
        Scrollable.ensureVisible(node,
            duration: const Duration(milliseconds: 160),
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
      }
    });
  }

  bool get live => widget.liveBounds != null && widget.host == editor.host;
  ColorScheme get colors => context.colorScheme;

  @override
  void dispose() {
    _liveSync?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  Future<bool> confirm(String title, String message, String action, String key) async =>
      await showFloatingDialog<bool>(
        context: context,
        child: Builder(
          builder: (ctx) => AlertDialog(
            title: title,
            actions: [
              TextButton(
                key: ValueKey('player-layout-$key-cancel'),
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消'),
              ),
              TextButton(
                key: ValueKey('player-layout-$key-confirm'),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(action),
              ),
            ],
            child: SingleChildScrollView(child: Text(message)),
          ),
        ),
      ) ??
      false;

  Future<void> cancel() async {
    if (saving) return;
    if (editor.dirty && !await confirm('放弃本次修改？', '尚未保存的布局修改将丢失。', '放弃', 'discard')) return;
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> commit() async {
    if (saving) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      if (editor.dirty) await AppSettingsController.instance.commitPlayerLayout(editor.draft);
      if (mounted) Navigator.of(context).pop();
    } catch (exception) {
      Log.logPrint(exception);
      if (mounted) {
        setState(() {
          saving = false;
          error = '保存失败，草稿已保留。请重试。';
        });
      }
    }
  }

  void update(VoidCallback callback) => setState(() {
        callback();
        selected = null;
        focused = null;
        collapsed = false;
      });

  Future<void> toggleScope() async {
    if (editor.scoped && !await confirm('恢复通用布局？', '当前场景将重新使用通用布局。', '恢复', 'scope')) return;
    if (mounted) update(editor.toggleScope);
  }

  Future<void> remove(PlayerActionId id) async {
    final last = editor.layout.values.expand((v) => v).length == 1;
    final reasons = [
      if (last) '移除最后一项后，画面不再显示控制按钮。',
      if (id == PlayerActionId.back) '将无法通过画面上的箭头返回或关闭对应窗格。',
      if (id == PlayerActionId.more) '自定义 OSC 和未放到画面上的功能将失去菜单入口。',
    ];
    if (reasons.isNotEmpty) {
      if (!editor.scoped) reasons.add('此操作影响所有使用通用布局的场景。');
      reasons.add('可在「播放设置 → 播放器布局」中恢复。');
      if (!await confirm('移除「${playerActionTitle(id)}」？', reasons.join('\n'), '移除', 'remove')) return;
    }
    if (mounted) update(() => editor.remove(id));
  }

  void place(PlayerActionId id, PlayerLayoutSlot slot, {PlayerActionId? before, int? index}) {
    if (!playerLayoutCanPlace(editor.host, slot, id)) return;
    if (before == id) return;
    if (before != null) {
      index = editor.layout[slot]!.where((a) => a != id).toList().indexOf(before);
    }
    setState(() {
      editor.place(id, slot, index: index);
      selected = id;
      focused = slot;
    });
  }

  Widget draggable(PlayerActionId id, Widget child) => playerLayoutDraggable(
      id: id,
      child: child,
      onStart: () {
        if (mounted) {
          setState(() {
            dragging = true;
            draggingPlaced = editor.slotOf(id) != null;
          });
        }
      },
      onEnd: () {
        if (mounted) setState(() => dragging = false);
      });

  Widget drop(PlayerLayoutSlot slot, Widget child, {PlayerActionId? before}) => DragTarget<PlayerActionId>(
      onWillAcceptWithDetails: (d) => playerLayoutCanPlace(editor.host, slot, d.data),
      onAcceptWithDetails: (d) => place(d.data, slot, before: before),
      builder: (_, items, __) => DecoratedBox(
          decoration: BoxDecoration(
              color: items.isEmpty ? null : colors.primary.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(8)),
          child: child));

  Widget region(PlayerLayoutSlot slot, Widget child) => drop(
      slot,
      GestureDetector(
          key: ValueKey('player-layout-focus-${editor.host.name}-${slot.name}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() {
                selected = null;
                focused = focused == slot ? null : slot;
                collapsed = false;
              }),
          child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: focused == slot ? colors.primary : AppPalette.white30, width: focused == slot ? 2 : 1)),
              child: child)));

  Widget item(PlayerAction action, PlayerLayoutSlot slot, PlayerOsdMetrics m, PlayerActionLayout layout) {
    final id = action.id;
    final label = switch (id) {
      PlayerActionId.title => live ? widget.liveTarget?.detail.value?.title ?? '直播间标题' : '直播间标题',
      PlayerActionId.quality => live ? widget.liveTarget?.qualityLineLabel ?? '清晰度 · 线路' : '清晰度 · 线路',
      PlayerActionId.line => live ? widget.liveTarget?.currentLineInfo.value ?? '线路' : '线路',
      _ => null,
    };
    return drop(
        slot,
        draggable(
            id,
            Tooltip(
                message: playerActionTitle(id),
                child: GestureDetector(
                    key: ValueKey('player-layout-item-${slot.name}-${id.name}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => select(id, slot),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          color: selected == id ? colors.primary.withValues(alpha: 0.4) : null),
                      child: live && widget.liveItems != null
                          ? ExcludeFocus(child: IgnorePointer(child: widget.liveItems!(action, slot, m, layout)))
                          : Center(
                              child: label == null
                                  ? Icon(playerActionIcon(id), color: AppPalette.white, size: m.icon)
                                  : Text(label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 14, color: AppPalette.white))),
                    )))),
        before: id);
  }

  Widget canvas({required bool playing}) {
    final target = playing ? widget.liveTarget : null;
    return ClipRRect(
        key: ValueKey('player-layout-surface-${editor.host.name}'),
        borderRadius: playing ? BorderRadius.zero : BorderRadius.circular(14),
        child: ColoredBox(
            color: playing ? AppPalette.transparent : const Color(0xff121722),
            child: Stack(fit: StackFit.expand, children: [
              if (!playing)
                DecoratedBox(
                    decoration: BoxDecoration(
                        gradient: RadialGradient(center: Alignment.topLeft, radius: 1.45, colors: [
                      Color.alphaBlend(colors.primary.withValues(alpha: .16), const Color(0xff202535)),
                      const Color(0xff0c1018)
                    ])),
                    child: LayoutBuilder(
                        builder: (_, c) => c.maxHeight < 144
                            ? const SizedBox.shrink()
                            : const Center(
                                child: Icon(AppIcons.playCircleOutline, size: 48, color: AppPalette.white24)))),
              PlayerOsdFrame(
                  host: editor.host,
                  layout: editor.scoped || editor.draft.base != null ? editor.layout : null,
                  vertical: playing ? target?.isVertical.value ?? false : false,
                  hasQuality: playing ? target?.hasMultipleQualities ?? true : true,
                  hasLine: playing ? target?.hasMultipleLines ?? true : true,
                  tileLabel: editor.host == PlayerHost.tile ? '第${(widget.tileIndex ?? 0) + 1}路' : null,
                  itemBuilder: item,
                  regionBuilder: region),
            ])));
  }

  Widget toolbar({bool foldable = false}) => SizedBox(
      height: 52,
      child: Row(children: [
        IconButton(tooltip: '取消', onPressed: cancel, icon: const GlyphIcon(Glyphs.close, size: 20)),
        Expanded(
            child: Text(widget.liveBounds == null ? '播放器布局' : '自定义 OSC',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyle.headline.of(context))),
        if (foldable)
          IconButton(
              tooltip: '收起面板',
              icon: const Icon(AppIcons.unfoldLess, size: 20),
              onPressed: () => setState(() => collapsed = true)),
        Tooltip(
          message: '撤销',
          child: PressSurface(
            key: const ValueKey('player-layout-undo'),
            fill: AppPalette.transparent,
            shape: AppShape.full,
            onPressed: editor.canUndo ? () => update(editor.undo) : null,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Center(
                child: Opacity(
                  opacity: editor.canUndo ? 1.0 : 0.38,
                  child: const Icon(AppIcons.undo, size: 20),
                ),
              ),
            ),
          ),
        ),
        FilledButton(
            key: const ValueKey('player-layout-done'),
            onPressed: commit,
            child: saving ? const ActivityIndicator(size: 16) : const Text('完成', maxLines: 1)),
        const SizedBox(width: 8),
      ]));

  Widget _layoutPill({
    Key? key,
    required String label,
    required bool selected,
    IconData? icon,
    VoidCallback? onPressed,
  }) {
    return PressSurface(
      key: key,
      fill: selected ? colors.primaryContainer : colors.surfaceContainerHigh,
      shape: AppShape.full,
      onPressed: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: selected ? colors.onPrimaryContainer : colors.onSurfaceVariant),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? colors.onPrimaryContainer : colors.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget scenes() => HorizontalEdgeFade(
        fadeExtent: 12,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            for (final host in PlayerHost.values)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _layoutPill(
                  key: ValueKey('player-layout-scene-${host.name}'),
                  label: playerLayoutHostTitle(host),
                  selected: host == editor.host,
                  icon: editor.draft.isScoped(host) ? AppIcons.tune : null,
                  onPressed: () => update(() => editor.host = host),
                ),
              ),
          ]),
        ),
      );

  Widget tools(PlayerActionId id) {
    final slot = editor.slotOf(id);
    if (slot == null) return const SizedBox.shrink();
    final ids = editor.layout[slot] ?? const <PlayerActionId>[];
    final i = ids.indexOf(id);
    final canMove = id != PlayerActionId.more;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
            child: Text(playerActionTitle(id),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyle.headline.of(context))),
        IconButton(
            tooltip: '左移',
            onPressed: canMove && i > 0 ? () => place(id, slot, index: i - 1) : null,
            icon: const Icon(AppIcons.arrowBack, size: 20)),
        IconButton(
            tooltip: '右移',
            onPressed: canMove && i < ids.length - 1 && ids[i + 1] != PlayerActionId.more
                ? () => place(id, slot, index: i + 1)
                : null,
            icon: const Icon(AppIcons.arrowForward, size: 20)),
        IconButton(
            key: ValueKey('player-layout-remove-${slot.name}-${id.name}'),
            tooltip: '移除',
            onPressed: () => remove(id),
            icon: Icon(AppIcons.deleteOutline, color: colors.error, size: 20)),
      ]),
      const SizedBox(height: 6),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final dest in PlayerLayoutSlot.values)
          if (playerLayoutCanPlace(editor.host, dest, id))
            _layoutPill(
              label: playerLayoutSlotTitle(dest),
              selected: dest == slot,
              onPressed: () {
                if (slot != dest) place(id, dest);
              },
            ),
      ]),
    ]);
  }

  Widget paletteItem(PlayerActionId id, {bool placed = false}) {
    final slot = focused ?? playerLayoutRecommendedSlot(editor.host, id);
    final allowed = playerLayoutCanPlace(editor.host, slot, id);
    final button = _layoutPill(
      key: ValueKey('player-layout-${placed ? "placed" : "palette"}-${id.name}'),
      label: playerActionTitle(id),
      selected: placed && selected == id,
      icon: playerActionIcon(id),
      onPressed: placed
          ? () => select(id, editor.slotOf(id)!)
          : allowed
              ? () => place(id, slot)
              : null,
    );
    return draggable(id, button);
  }

  Widget panel({bool header = false, bool foldable = false}) {
    final placed = editor.layout.values.expand((v) => v).where(editor.available.contains).toList();
    final palette = editor.available.where((id) => !placed.contains(id));
    return ClipRRect(
        key: const ValueKey('player-layout-palette-return'),
        borderRadius: BorderRadius.circular(16),
        child: ColoredBox(
            color: colors.surfaceContainerLow,
            child: Column(children: [
              if (header) toolbar(foldable: foldable),
              if (dragging && draggingPlaced)
                DragTarget<PlayerActionId>(
                    onWillAcceptWithDetails: (d) => placed.contains(d.data),
                    onAcceptWithDetails: (d) => remove(d.data),
                    builder: (_, items, __) => Container(
                        key: const ValueKey('player-layout-trash'),
                        alignment: Alignment.center,
                        height: 32,
                        color: items.isEmpty ? colors.surfaceContainerHigh : colors.errorContainer,
                        child: const Text('拖到这里移除'))),
              Expanded(
                  child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        0,
                        6,
                        0,
                        BottomPadding.of(context, minimum: 16),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (error != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text(error!, style: TextStyle(color: colors.error)),
                          ),
                        scenes(),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
                              Text(editor.scoped ? '仅此场景' : '通用布局',
                                  style: AppTextStyle.subheadline.of(context, emphasized: true)),
                              TextButton(
                                  key: const ValueKey('player-layout-scope'),
                                  onPressed: toggleScope,
                                  child: Text(editor.scoped ? '恢复通用布局' : '为此场景单独设置')),
                            ]),
                            Text(editor.scoped ? '仅影响${playerLayoutHostTitle(editor.host)}。' : '修改将同步到所有使用通用布局的场景。',
                                style: AppTextStyle.footnote.of(context)),
                            if (SystemPlaybackHud.ownsTransportControls)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text('系统播放 HUD 已接管播放/暂停，应用 OSD 会自动避开其控制区域。',
                                    style: AppTextStyle.footnote.of(context).copyWith(color: colors.primary)),
                              ),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Container(height: 0.5, color: colors.outlineVariant),
                            ),
                            if (selected != null && placed.contains(selected))
                              KeyedSubtree(key: _toolsKey, child: tools(selected!))
                            else
                              Text(
                                  focused == null
                                      ? '点选画面中的按钮进行调整，也可以拖动换位。'
                                      : '添加到${playerLayoutSlotTitle(focused!)}，再点分区取消选择。',
                                  style: AppTextStyle.footnote.of(context)),
                            const SizedBox(height: 12),
                            Text('控制项素材', style: AppTextStyle.headline.of(context)),
                            const SizedBox(height: 6),
                            if (palette.isEmpty) const Text('所有控件均已添加'),
                            Wrap(spacing: 6, runSpacing: 6, children: [for (final id in palette) paletteItem(id)]),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Container(height: 0.5, color: colors.outlineVariant),
                            ),
                            Text('已添加 · 包含空间不足时收起的控件', style: AppTextStyle.subheadline.of(context, emphasized: true)),
                            const SizedBox(height: 6),
                            Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [for (final id in placed) paletteItem(id, placed: true)]),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Container(height: 0.5, color: colors.outlineVariant),
                            ),
                            Wrap(spacing: 8, children: [
                              TextButton(
                                  key: const ValueKey('player-layout-reset'),
                                  onPressed: () => update(() => editor.reset()),
                                  child: Text(editor.scoped ? '恢复本场景默认' : '恢复通用布局默认')),
                              TextButton(
                                  key: const ValueKey('player-layout-reset-all'),
                                  onPressed: editor.draft.isEmpty ? null : () => update(() => editor.reset(all: true)),
                                  child: const Text('全部恢复默认')),
                            ]),
                          ]),
                        ),
                      ]))),
            ])));
  }

  Widget simulated() {
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: colors.surface,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          safe.left,
          safe.top,
          safe.right,
          0,
        ),
        child: Column(children: [
          toolbar(),
          Expanded(
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                  child: LayoutBuilder(builder: (_, c) {
                    final side = c.maxWidth >= 640 && c.maxWidth > c.maxHeight * 1.12;
                    final stage = Center(
                        key: const ValueKey('player-layout-stage'),
                        child: AspectRatio(
                            key: ValueKey('player-layout-mock-${editor.host.name}'),
                            aspectRatio: 16 / 9,
                            child: canvas(playing: false)));
                    if (side) {
                      return Row(children: [
                        Expanded(child: stage),
                        const SizedBox(width: 12),
                        SizedBox(width: math.min(350, c.maxWidth * 0.43), child: panel()),
                      ]);
                    }
                    final h = math.min(c.maxWidth * 9 / 16, c.maxHeight * .57);
                    return Column(children: [
                      SizedBox(height: h, child: stage),
                      const SizedBox(height: 8),
                      Expanded(child: panel()),
                    ]);
                  }))),
        ]),
      ),
    );
  }

  /// 在原视频上覆盖可交互控件，不建立第二个播放器。优先利用聊天栏或视频下方空间。
  Widget liveEditor(Rect rect, Size size) {
    final safe = MediaQuery.paddingOf(context);
    final leftSpace = rect.left - safe.left;
    final topSpace = rect.top - safe.top;
    final rightSpace = size.width - rect.right - safe.right;
    final bottomSpace = size.height - rect.bottom - safe.bottom;
    final horizontal = math.max(leftSpace, rightSpace);
    final vertical = math.max(topSpace, bottomSpace);
    final side = horizontal >= 300 || (vertical < 230 && size.width >= 620);
    final width =
        side ? math.min(360.0, horizontal >= 300 ? horizontal : size.width * .47) : size.width - safe.horizontal;
    final height = side
        ? size.height - safe.vertical
        : (vertical >= 230
            ? vertical
            : math.min(
                size.height - safe.vertical, math.max(120.0, math.min(400.0, (size.height - safe.vertical) * .64))));
    final overlaps = side ? horizontal < width : vertical < height;
    final reveal = dragging && overlaps && !draggingPlaced;
    return Stack(children: [
      Positioned.fill(child: IgnorePointer(child: ColoredBox(color: AppPalette.black.withValues(alpha: .16)))),
      Positioned.fromRect(rect: rect, child: canvas(playing: true)),
      if (collapsed)
        Positioned(
            right: safe.right + 8,
            top: math.max(safe.top, rect.center.dy - 22),
            child: FilledButton(
                onPressed: () => setState(() => collapsed = false),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(AppIcons.tune, size: 16),
                    SizedBox(width: 4),
                    Text('编辑'),
                  ],
                )))
      else
        Positioned(
            left: side && leftSpace >= width ? safe.left : null,
            right: side && leftSpace >= width ? null : safe.right,
            top: !side && topSpace >= height ? safe.top : null,
            bottom: !side && topSpace >= height ? null : safe.bottom,
            width: width,
            height: height,
            child: IgnorePointer(
                ignoring: reveal,
                child: Opacity(opacity: reveal ? 0 : 1, child: panel(header: true, foldable: overlaps)))),
    ]);
  }

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) cancel();
      },
      child: CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): cancel},
          child: Focus(
              autofocus: true,
              child: AbsorbPointer(
                  absorbing: saving,
                  child: LayoutBuilder(builder: (_, c) {
                    final rect = live ? widget.liveBounds?.call() : null;
                    return rect == null || rect.isEmpty ? simulated() : liveEditor(rect, c.biggest);
                  })))));
}
