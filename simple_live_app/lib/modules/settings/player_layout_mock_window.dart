/// 播放器布局的**模拟窗口**：可视化编辑器里的可拖拽画布。
///
/// 它只画「槽位 → 簇」的摆放，不接真实播放器：返回键、标题、`⋮` 都画成可拖拽的
/// 结构项 chip，按下不触发播放器行为。窗口固定 16:9（与播放画面一致），顶栏/底栏
/// 是压在画面上的渐变层，而不是两条独立工具条——这是为了让它看起来像播放器，
/// 而不是一张设置表格。
///
/// 交互约定（[interactive] 为真时）：
/// * 已放置的控制项可拖走（桌面立即拖、触屏长按拖）；
/// * 每项前的插入目标接受「放到这一项之前」，区域末尾的追加目标接受「放到最后」；
/// * 每个动作能落哪个槽位由 `playerLayoutCanPlace` 统一判定（返回/标题只进左上，
///   `⋮` 只进当前宿主的右簇）；
/// * 每项带一个小 × 直接移除。
library;

import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_views.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';
import 'package:simple_live_app/modules/live_room/player/player_layout.dart';

/// 拖拽时携带的数据：拖的是谁、从哪个槽位来（托盘来的没有来源）。
class PlayerLayoutDragPayload {
  const PlayerLayoutDragPayload({required this.id, this.from});

  final PlayerActionId id;
  final PlayerLayoutSlot? from;
}

/// 把这个 chip 变成可拖拽项。桌面立即拖，触屏长按拖——
/// 触屏若用立即拖，手指一按在 chip 上就没法滚页面了。
Widget playerLayoutDraggable({
  required PlayerActionId id,
  required Widget child,
  PlayerLayoutSlot? from,
  bool enabled = true,
  bool compact = false,
}) {
  if (!enabled) {
    return child;
  }
  final payload = PlayerLayoutDragPayload(id: id, from: from);
  final feedback = Material(
    type: MaterialType.transparency,
    child: PlayerLayoutChip(id: id, compact: compact),
  );
  final whenDragging = Opacity(opacity: 0.35, child: child);
  if (AppSettingsController.isDesktop) {
    return Draggable<PlayerLayoutDragPayload>(
      data: payload,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: feedback,
      childWhenDragging: whenDragging,
      child: child,
    );
  }
  return LongPressDraggable<PlayerLayoutDragPayload>(
    data: payload,
    delay: kLongPressTimeout,
    dragAnchorStrategy: pointerDragAnchorStrategy,
    feedback: feedback,
    childWhenDragging: whenDragging,
    child: child,
  );
}

const double _kBarHeight = 48;
const double _kChipHeight = 32;

/// 编辑器的 motion 档位：悬停/选中这类小状态 160ms，chip 入场 200ms。
/// 再大的转场（换场景/切只读）留给页面层。
const Duration _kStateMotion = Duration(milliseconds: 160);
const Duration _kChipEnterMotion = Duration(milliseconds: 200);

/// 预览窗自身窄于这个宽度就自动收成图标 chip。
///
/// 不能只看屏幕宽：高分屏上编辑器两栏一摆，窗口本身可能只剩一千出头，而文字
/// chip 在左右两簇各占一半的布局里需要约 1500 才不互相裁切（全屏左簇会同时出现
/// 播放/暂停、刷新、弹幕、清晰度、线路…）。所以用预览窗自己的宽度作判据。
const double _kAutoCompactMockWidth = 1500;

/// 只读/编辑器共用的模拟播放窗口。
///
/// [layout] 用槽位表而不是 `PlayerActionLayout`：编辑器要展示的正是用户配置的
/// 槽位顺序（不跑宽度收纳），也要在这份表上增删。
class PlayerLayoutMockWindow extends StatelessWidget {
  const PlayerLayoutMockWindow({
    super.key,
    required this.host,
    required this.layout,
    this.interactive = false,
    this.compact = false,
    this.alignment = Alignment.center,
    this.focusedSlot,
    this.onFocusSlot,
    this.onDrop,
    this.onRemove,
  });

  final PlayerHost host;
  final Map<PlayerLayoutSlot, List<PlayerActionId>> layout;
  final bool interactive;

  /// 预览在可用区域里的位置。宽屏编辑器用 topCenter，让预览顶边和右侧面板齐平。
  final Alignment alignment;

  /// 强制紧凑：手机窄屏由页面传 true。桌面即使屏幕很宽，预览窗自身窄于
  /// [_kAutoCompactMockWidth] 时也会自动收成图标（见 build 里的 LayoutBuilder）。
  final bool compact;

  /// 当前聚焦的落点：点素材时优先加到这一簇。null＝按推荐位置添加。
  final PlayerLayoutSlot? focusedSlot;

  /// 点聚焦块时回调；再点同一块传 null（取消聚焦）。传 null 不显示聚焦块。
  final ValueChanged<PlayerLayoutSlot?>? onFocusSlot;
  final void Function(
    PlayerLayoutSlot slot,
    int index,
    PlayerLayoutDragPayload payload,
  )? onDrop;
  final void Function(PlayerActionId id)? onRemove;

  bool get _hasTop => hasTopCluster(host);

  bool get _canFocus => interactive && onFocusSlot != null;

  void _toggleFocus(PlayerLayoutSlot slot) {
    onFocusSlot?.call(focusedSlot == slot ? null : slot);
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: AspectRatio(
        key: ValueKey('player-layout-surface-${host.name}'),
        aspectRatio: 16 / 9,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // 手机传进来的 compact 是硬开关；桌面把窗口拉窄时这里再按预览窗
            // 实际宽度自动收一档（见 _kAutoCompactMockWidth）。
            final dense = compact || constraints.maxWidth < _kAutoCompactMockWidth;
            return DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                    gradient: const RadialGradient(
                      center: Alignment.topLeft,
                      radius: 1.5,
                      colors: [Color(0xFF232733), Color(0xFF111218)],
                    ),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Center(
                        child: Icon(
                          Icons.play_circle_outline_rounded,
                          color: Colors.white.withValues(alpha: 0.22),
                          size: 56,
                        ),
                      ),
                      // 聚焦块必须在条带下面：条带上的 chip 仍要先收到点击，空白处
                      // 才落到聚焦层；条带本身另有 `_focusTap` 兜住整片区域。
                      if (_canFocus)
                        Positioned.fill(
                          child: _buildFocusTapLayer(context),
                        ),
                      if (_hasTop)
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          child: _buildTopBar(context, dense),
                        ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: _buildBottomBar(context, dense),
                      ),
                      // 描边画在最上层：条带的渐变会盖住背景层里的边框，看起来像断线。
                      if (_canFocus)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: _buildFocusOverlay(context),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- 顶栏

  Widget _buildTopBar(BuildContext context, bool dense) {
    return Container(
      height: _kBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: 0.78),
            Colors.transparent,
          ],
        ),
      ),
      child: Row(
        children: [
          // 左上角：返回/标题都在这个槽位里，谁被移除就少谁。
          Expanded(
            child: _focusTap(
              PlayerLayoutSlot.topLeft,
              _buildTopLeftRegion(context, dense),
            ),
          ),
          // 右上簇靠右贴住窗口边缘：用 Expanded + Align 挤掉左簇收缩后留下的空档。
          Expanded(
            child: _focusTap(
              PlayerLayoutSlot.topRight,
              Align(
                alignment: Alignment.centerRight,
                child: _buildRegion(context, PlayerLayoutSlot.topRight, dense),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopLeftRegion(BuildContext context, bool dense) {
    final ids = layout[PlayerLayoutSlot.topLeft] ?? const <PlayerActionId>[];
    if (ids.isEmpty) {
      // 空槽位不再单独画「拖入…」小胶囊：整块聚焦区就是落点（见 _buildFocusTapLayer）。
      return const SizedBox.shrink();
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: _buildRegion(context, PlayerLayoutSlot.topLeft, dense),
    );
  }

  // ---------------------------------------------------------------- 底栏

  Widget _buildBottomBar(BuildContext context, bool dense) {
    return Container(
      height: _kBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Colors.black.withValues(alpha: 0.78),
            Colors.transparent,
          ],
        ),
      ),
      child: Row(
        children: [
          if (host == PlayerHost.tile) _focusTap(PlayerLayoutSlot.barLeft, _buildNamePill()),
          // 两簇各占一半：左簇贴左，右簇在 Align 里贴右。左簇不能再用 loose
          // Flexible——它收缩后留下的空档会留在整行末尾，把右簇顶到中间。
          Expanded(
            child: _focusTap(
              PlayerLayoutSlot.barLeft,
              _buildRegion(context, PlayerLayoutSlot.barLeft, dense),
            ),
          ),
          Expanded(
            child: _focusTap(
              PlayerLayoutSlot.barRight,
              Align(
                alignment: Alignment.centerRight,
                child: _buildRegion(context, PlayerLayoutSlot.barRight, dense),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- 聚焦块

  /// 把一整簇包成点击聚焦区：点条带空白处也能聚焦，chip 自己的手势仍优先。
  Widget _focusTap(PlayerLayoutSlot slot, Widget child) {
    if (!_canFocus) {
      return child;
    }
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => _toggleFocus(slot),
      child: child,
    );
  }

  /// 四个（小窗/格子两个）聚焦块的位置。有顶栏按 2×2 分，没有顶栏按左右两列分。
  List<({PlayerLayoutSlot slot, Rect rect})> _focusBlocks(Size size) {
    final width = size.width;
    final height = size.height;
    if (_hasTop) {
      final halfWidth = width / 2;
      final halfHeight = height / 2;
      return [
        (
          slot: PlayerLayoutSlot.topLeft,
          rect: Rect.fromLTWH(0, 0, halfWidth, halfHeight),
        ),
        (
          slot: PlayerLayoutSlot.topRight,
          rect: Rect.fromLTWH(halfWidth, 0, width - halfWidth, halfHeight),
        ),
        (
          slot: PlayerLayoutSlot.barLeft,
          rect: Rect.fromLTWH(0, halfHeight, halfWidth, height - halfHeight),
        ),
        (
          slot: PlayerLayoutSlot.barRight,
          rect: Rect.fromLTWH(
            halfWidth,
            halfHeight,
            width - halfWidth,
            height - halfHeight,
          ),
        ),
      ];
    }
    final halfWidth = width / 2;
    return [
      (
        slot: PlayerLayoutSlot.barLeft,
        rect: Rect.fromLTWH(0, 0, halfWidth, height),
      ),
      (
        slot: PlayerLayoutSlot.barRight,
        rect: Rect.fromLTWH(halfWidth, 0, width - halfWidth, height),
      ),
    ];
  }

  /// 聚焦块本身就是落点：整块都能接住拖拽（追加到该簇末尾），不用再对准
  /// 条带里的「拖到这里」小胶囊。条带上的逐项插入/追加目标仍在上面一层，
  /// 拖到 chip 附近时仍可精确排序。
  Widget _buildFocusTapLayer(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final blocks = _focusBlocks(constraints.biggest);
        return Stack(
          children: [
            for (final block in blocks)
              Positioned.fromRect(
                rect: block.rect,
                child: DragTarget<PlayerLayoutDragPayload>(
                  onWillAcceptWithDetails: (details) => playerLayoutCanPlace(host, block.slot, details.data.id),
                  onAcceptWithDetails: (details) => onDrop?.call(
                    block.slot,
                    (layout[block.slot] ?? const <PlayerActionId>[]).length,
                    details.data,
                  ),
                  builder: (context, candidates, rejected) {
                    final hovering = candidates.isNotEmpty;
                    return GestureDetector(
                      key: ValueKey(
                        'player-layout-focus-${host.name}-${block.slot.name}',
                      ),
                      behavior: HitTestBehavior.translucent,
                      onTap: () => _toggleFocus(block.slot),
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: AnimatedContainer(
                          duration: _kStateMotion,
                          curve: Curves.easeOut,
                          decoration: BoxDecoration(
                            color: hovering ? scheme.primary.withValues(alpha: 0.12) : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildFocusOverlay(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final blocks = _focusBlocks(constraints.biggest);
        return Stack(
          children: [
            for (final block in blocks)
              Positioned.fromRect(
                // 内缩 3px：块与块之间留出缝，外圈也不会贴着窗口圆角。
                rect: block.rect.deflate(3),
                child: _PlayerLayoutFocusBlock(
                  focused: focusedSlot == block.slot,
                  scheme: scheme,
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildNamePill() {
    return Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(4),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            "主播名",
            style: TextStyle(color: Colors.white70, fontSize: 10),
          ),
          Icon(Icons.arrow_drop_down, color: Colors.white54, size: 14),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- 区域

  Widget _buildRegion(BuildContext context, PlayerLayoutSlot slot, bool dense) {
    final ids = layout[slot] ?? const <PlayerActionId>[];
    final reverse = slot == PlayerLayoutSlot.topRight || slot == PlayerLayoutSlot.barRight;
    if (ids.isEmpty) {
      // 空簇也交给聚焦块接拖拽；这里再放「拖到这里」会和块标签重复。
      return const SizedBox.shrink();
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: reverse,
      child: Row(
        children: [
          for (var i = 0; i < ids.length; i++)
            _buildDropTarget(
              context,
              key: ValueKey('player-layout-insert-${slot.name}-$i'),
              slot: slot,
              index: i,
              child: _buildChip(context, slot, ids[i], dense),
            ),
        ],
      ),
    );
  }

  Widget _buildChip(
    BuildContext context,
    PlayerLayoutSlot slot,
    PlayerActionId id,
    bool dense,
  ) {
    final chip = PlayerLayoutChip(
      id: id,
      slot: slot,
      compact: dense,
      interactive: interactive,
      onRemove: interactive && onRemove != null ? () => onRemove!(id) : null,
    );
    return KeyedSubtree(
      key: ValueKey('player-layout-item-${slot.name}-${id.name}'),
      // 入场动效只跑一次：TweenAnimationBuilder 的 end 恒为 1，后续重建不会重播。
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: _kChipEnterMotion,
        curve: Curves.easeOutCubic,
        builder: (context, value, child) {
          return Opacity(
            opacity: value,
            child: Transform.scale(
              scale: 0.92 + 0.08 * value,
              child: child,
            ),
          );
        },
        child: playerLayoutDraggable(
          id: id,
          from: slot,
          enabled: interactive,
          compact: dense,
          child: chip,
        ),
      ),
    );
  }

  Widget _buildDropTarget(
    BuildContext context, {
    required Key key,
    required PlayerLayoutSlot slot,
    required int index,
    required Widget child,
  }) {
    if (!interactive) {
      return child;
    }
    final scheme = Theme.of(context).colorScheme;
    return DragTarget<PlayerLayoutDragPayload>(
      key: key,
      onWillAcceptWithDetails: (details) => _canAccept(slot, details.data),
      onAcceptWithDetails: (details) => onDrop?.call(slot, index, details.data),
      builder: (context, candidates, rejected) {
        final hovering = candidates.isNotEmpty;
        return AnimatedContainer(
          duration: _kStateMotion,
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            color: hovering ? scheme.primary.withValues(alpha: 0.18) : Colors.transparent,
            // 边框宽度恒定 1px：只换颜色，悬停时不会把相邻 chip 挤动。
            border: Border.all(
              color: hovering ? scheme.primary : Colors.transparent,
              width: 1,
            ),
          ),
          child: child,
        );
      },
    );
  }

  bool _canAccept(PlayerLayoutSlot slot, PlayerLayoutDragPayload payload) {
    return playerLayoutCanPlace(host, slot, payload.id);
  }
}

/// 聚焦块的描边与底色；落点提示交给画布下方的说明，块内不再写文字。
///
/// 只负责画：点击命中由下面那层 [PlayerLayoutMockWindow._buildFocusTapLayer]
/// 接管（这层整体包在 `IgnorePointer` 里）。
class _PlayerLayoutFocusBlock extends StatelessWidget {
  const _PlayerLayoutFocusBlock({
    required this.focused,
    required this.scheme,
  });

  final bool focused;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: _kStateMotion,
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: focused ? scheme.primary.withValues(alpha: 0.10) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: focused ? scheme.primary : Colors.white.withValues(alpha: 0.14),
          width: focused ? 2 : 1,
        ),
      ),
    );
  }
}

/// 模拟窗口与托盘共用的控制项 chip。
///
/// [slot] 非空时 × 的 key 带上槽位名，测试与无障碍都能区分同一动作在不同区域。
/// [compact] 只留图标与 ×：高 PPI 手机的逻辑宽度放不下「图标 + 名称」，文字会把
/// 每簇撑出可视区；拖拽指示点也一并省掉（触屏本来就是长按整颗 chip 拖动）。
class PlayerLayoutChip extends StatelessWidget {
  const PlayerLayoutChip({
    super.key,
    required this.id,
    this.slot,
    this.interactive = false,
    this.compact = false,
    this.onRemove,
  });

  final PlayerActionId id;
  final PlayerLayoutSlot? slot;
  final bool interactive;
  final bool compact;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final label = id == PlayerActionId.title ? "直播间标题 · 主播名" : playerActionTitle(id);
    final removeKey = slot == null ? null : ValueKey('player-layout-remove-${slot!.name}-${id.name}');
    return Container(
      height: _kChipHeight,
      margin: const EdgeInsets.symmetric(horizontal: 2),
      padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 7),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (interactive && !compact) ...[
            const Icon(Icons.drag_indicator, color: Colors.white38, size: 14),
            const SizedBox(width: 3),
          ],
          Icon(
            playerActionIcon(id),
            color: Colors.white70,
            size: id == PlayerActionId.title ? 15 : 16,
          ),
          if (!compact) ...[
            const SizedBox(width: 4),
            // 不能包 Flexible：这个 Row 在 `_buildRegion` 的横向 SingleChildScrollView
            // 里，主轴是无界宽，flex 孩子会直接抛「non-zero flex but incoming width
            // constraints are unbounded」。溢出由外层滚动兜住（标题保留省略参数，
            // 放进有界宿主时仍会截断）。
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ],
          if (interactive && onRemove != null) ...[
            SizedBox(width: compact ? 3 : 4),
            InkWell(
              key: removeKey,
              onTap: onRemove,
              borderRadius: BorderRadius.circular(8),
              child: const Icon(
                Icons.close,
                color: Colors.white54,
                size: 13,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
