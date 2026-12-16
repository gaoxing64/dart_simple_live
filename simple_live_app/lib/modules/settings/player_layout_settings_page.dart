/// 「播放器布局」的一站式页面：场景切换、作用域、预览与拖拽编辑都在同一页。
///
/// 页面骨架按播放器来画：一块 16:9 的模拟窗口占据主要空间，下方是操作提示；
/// 右侧（窄屏时折叠到窗口下方）是「控制项素材」面板。顶部可以直接切换场景，
/// 但四个场景默认共享**一份通用布局**：任何场景里改动都同步到全部场景；想让
/// 某个场景不一样，点「为此场景单独设置」把它 fork 出来即可。
///
/// 数据仍在 `AppSettingsController` 里，每次拖放/点击立即落盘，没有「保存」
/// 按钮；AppBar 上的撤销只回滚最近一次操作，「完成」只负责返回。
///
/// [PlayerLayoutMockWindow] 负责窗口的几何、槽位渲染与拖放目标；这一页只负责
/// 当前场景的数据、落点校验与落盘。
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';
import 'package:simple_live_app/modules/live_room/player/player_layout.dart';
import 'package:simple_live_app/modules/settings/player_layout_mock_window.dart';

class PlayerLayoutSettingsPage extends StatefulWidget {
  const PlayerLayoutSettingsPage({
    super.key,
    this.host = PlayerHost.windowed,
  });

  final PlayerHost host;

  @override
  State<PlayerLayoutSettingsPage> createState() => _PlayerLayoutSettingsPageState();
}

class _PlayerLayoutSettingsPageState extends State<PlayerLayoutSettingsPage> {
  /// 窄于这个宽度时右侧素材面板折叠到窗口下方：两栏布局会把 16:9 窗口压得太小。
  static const double _wideBreakpoint = 900;

  /// 再窄于这个逻辑宽度（高 PPI 手机常见 360~430）就把 chip 压成纯图标：
  /// 「图标 + 名称 + ×」在 16:9 窗口的每簇里放不下，两端会被裁掉。判断用逻辑
  /// 宽度而不是 PPI——Flutter 的布局尺寸本来就随 DPR 缩小，同一块屏幕 PPI 越高、
  /// 可用逻辑宽度越小。
  static const double _compactChipBreakpoint = 600;

  /// 小状态（聚焦、变暗）与页面级转场（换场景、切只读）的 motion 档位。
  static const Duration _stateMotion = Duration(milliseconds: 160);
  static const Duration _enterMotion = Duration(milliseconds: 200);
  static const Duration _viewMotion = Duration(milliseconds: 220);

  late PlayerHost _host;
  late Map<PlayerLayoutSlot, List<PlayerActionId>> _layout;

  /// 点选素材时的目标簇；null＝按推荐位置添加。点画面分区切换，再点同一块取消。
  PlayerLayoutSlot? _focusedSlot;

  /// 最近一次操作前的布局，供 AppBar 的撤销使用。切换场景时清空。
  final List<PlayerLayoutOverride> _history = [];

  /// 场景条与各 tab 的 key，用来测量选中胶囊的真实位置和宽度。
  final GlobalKey _sceneTrackKey = GlobalKey();
  final Map<PlayerHost, GlobalKey> _sceneTabKeys = {
    for (final host in kPlayerLayoutHostOrder) host: GlobalKey(),
  };
  Rect? _sceneIndicatorRect;

  @override
  void initState() {
    super.initState();
    _host = widget.host;
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // tab 宽度由文字决定，无法用固定比例算胶囊位置；首帧和尺寸变化后量一次。
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncSceneIndicator());
  }

  Rect? _sceneTabRect(PlayerHost host) {
    final track = _sceneTrackKey.currentContext?.findRenderObject();
    final tab = _sceneTabKeys[host]?.currentContext?.findRenderObject();
    if (track is! RenderBox || tab is! RenderBox) {
      return null;
    }
    return tab.localToGlobal(Offset.zero, ancestor: track) & tab.size;
  }

  void _syncSceneIndicator() {
    if (!mounted) {
      return;
    }
    final rect = _sceneTabRect(_host);
    if (rect == null || rect == _sceneIndicatorRect) {
      return;
    }
    setState(() => _sceneIndicatorRect = rect);
  }

  List<PlayerLayoutSlot> get _slots => playerLayoutSlotsFor(_host);

  void _load() {
    final source = AppSettingsController.instance.playerLayoutFor(_host);
    _layout = {
      for (final slot in _slots) slot: List<PlayerActionId>.of(source[slot] ?? const []),
    };
  }

  PlayerLayoutOverride _snapshot() => {
        for (final slot in _slots) slot: List<PlayerActionId>.of(_layout[slot] ?? const []),
      };

  void _save() {
    final settings = AppSettingsController.instance;
    settings.setPlayerLayout(_host, _layout);
    final saved = settings.playerLayoutFor(_host);
    if (!mounted) {
      return;
    }
    setState(() {
      _layout = {
        for (final slot in _slots) slot: List<PlayerActionId>.of(saved[slot] ?? const []),
      };
    });
  }

  void _change(VoidCallback change) {
    final before = _snapshot();
    setState(() {
      change();
      _history.add(before);
      if (_history.length > 50) {
        _history.removeAt(0);
      }
    });
    _save();
  }

  void _undo() {
    if (_history.isEmpty) {
      return;
    }
    final previous = _history.removeLast();
    setState(() {
      _layout = {
        for (final slot in _slots) slot: List<PlayerActionId>.of(previous[slot] ?? const []),
      };
    });
    _save();
  }

  void _reset() {
    AppSettingsController.instance.resetPlayerLayout(_host);
    setState(() {
      _history.clear();
      _load();
    });
  }

  void _resetAll() {
    final settings = AppSettingsController.instance;
    if (!settings.hasCustomPlayerLayout) {
      return;
    }
    settings.resetAllPlayerLayouts();
    setState(() {
      _history.clear();
      _load();
    });
  }

  void _switchHost(PlayerHost host) {
    if (host == _host) {
      return;
    }
    // 目标 tab 已在布局里，点击当下就能量到，胶囊可以从这一帧开始滑。
    final rect = _sceneTabRect(host);
    setState(() {
      _host = host;
      _focusedSlot = null;
      _history.clear();
      _load();
      if (rect != null) {
        _sceneIndicatorRect = rect;
      }
    });
    if (rect == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncSceneIndicator());
    }
  }

  bool _canDrop(PlayerLayoutSlot slot, PlayerActionId id) {
    return playerLayoutCanPlace(_host, slot, id);
  }

  String _placementHint(PlayerLayoutSlot slot, PlayerActionId id) {
    if (id == PlayerActionId.title || id == PlayerActionId.back) {
      return "返回/标题只能放在左上角";
    }
    if (id == PlayerActionId.more) {
      return hasTopCluster(_host) ? "「更多」只能放在右上角" : "「更多」只能放在右下角";
    }
    if (slot == PlayerLayoutSlot.topLeft) {
      return "普通控制项不能放在左上角";
    }
    return "这一项不能放在${playerLayoutSlotTitle(slot)}";
  }

  void _onDrop(
    PlayerLayoutSlot slot,
    int index,
    PlayerLayoutDragPayload payload,
  ) {
    if (!_canDrop(slot, payload.id)) {
      SmartDialog.showToast(_placementHint(slot, payload.id));
      return;
    }
    _change(() {
      int? sourceIndex;
      for (final ids in _layout.values) {
        final i = ids.indexOf(payload.id);
        if (i >= 0) {
          sourceIndex = i;
          ids.removeAt(i);
          break;
        }
      }
      var insert = index;
      // 同区搬家：目标索引是按「还没移除来源」的列表算的，移除后要回退一位。
      if (payload.from == slot && sourceIndex != null && sourceIndex < index) {
        insert--;
      }
      final ids = _layout[slot] ??= <PlayerActionId>[];
      ids.insert(insert.clamp(0, ids.length), payload.id);
    });
  }

  Future<void> _remove(PlayerActionId id) async {
    if (!_layout.values.any((ids) => ids.contains(id))) {
      return;
    }
    final confirmed = await _confirmRemoval(id);
    if (confirmed != true || !mounted) {
      return;
    }
    _change(() {
      for (final ids in _layout.values) {
        ids.remove(id);
      }
    });
  }

  /// 移除前的确认：清空最后一项，或拿掉返回/更多/关闭这一路这类关键件。
  ///
  /// 这两个条件可以同时成立（例如全屏只剩返回键），文案合并成一次确认，
  /// 不做连弹两框。
  Future<bool?> _confirmRemoval(PlayerActionId id) {
    final reasons = <String>[];
    final isLast = _placed.length == 1;
    if (isLast) {
      reasons.add("这是当前场景的最后一项，移除后悬浮层会完全隐藏，可随时在本页重新添加。");
    }
    switch (id) {
      case PlayerActionId.back:
        reasons.add("全屏左上角将不再显示返回键；退出全屏仍可用 Esc 或系统返回手势。");
        break;
      case PlayerActionId.more:
        // 只数真正会进「更多」抽屉的普通动作；返回/标题/更多自身不是抽屉行。
        final hidden = playerLayoutAvailableFor(
          _host,
          isTouch: !AppSettingsController.isDesktop,
          canSmallWindow: AppSettingsController.isDesktop || Platform.isAndroid,
        ).where((item) {
          if (item == PlayerActionId.title || item == PlayerActionId.back || item == PlayerActionId.more) {
            return false;
          }
          return !_placed.contains(item);
        }).length;
        reasons.add(
          hidden > 0 ? "当前有 $hidden 项控制没有放在画面上，移除后它们将无法从「更多」打开。" : "移除后，没放在画面上的控制项将无法从「更多」打开。",
        );
        break;
      case PlayerActionId.closeTile:
        reasons.add("多开格子将不再有单独的关闭按钮；退出多开时仍会关闭全部副格。");
        break;
      default:
        if (!isLast) {
          return Future.value(true);
        }
    }
    final title = switch (id) {
      PlayerActionId.back => "移除「返回」？",
      PlayerActionId.more => "移除「更多」？",
      PlayerActionId.closeTile => "移除「关闭这一路」？",
      _ => "清空当前场景？",
    };
    return Get.dialog<bool>(
      AlertDialog(
        title: Text(title),
        content: Text(reasons.join("\n\n")),
        actions: [
          TextButton(
            key: const ValueKey("player-layout-remove-cancel"),
            onPressed: () => Get.back(result: false),
            child: const Text("取消"),
          ),
          FilledButton(
            key: const ValueKey("player-layout-remove-confirm"),
            onPressed: () => Get.back(result: true),
            child: const Text("移除"),
          ),
        ],
      ),
    );
  }

  /// 点击素材快捷添加：有聚焦区就进聚焦区，否则按推荐位置落位。
  ///
  /// 聚焦区不吃「放不进去」的项：例如聚焦左上角时点普通动作，只提示、不改布局，
  /// 否则用户会以为点击落到了别处。
  void _quickAdd(PlayerActionId id) {
    if (_placed.contains(id)) {
      return;
    }
    final focused = _focusedSlot;
    if (focused != null && _slots.contains(focused)) {
      if (!_canDrop(focused, id)) {
        SmartDialog.showToast(_placementHint(focused, id));
        return;
      }
      _addToSlot(focused, id);
      return;
    }
    var slot = playerLayoutRecommendedSlot(_host, id);
    if (!_slots.contains(slot)) {
      slot = PlayerLayoutSlot.barRight;
    }
    _addToSlot(slot, id);
  }

  void _addToSlot(PlayerLayoutSlot slot, PlayerActionId id) {
    _change(() {
      final ids = _layout[slot] ??= <PlayerActionId>[];
      if (!ids.contains(id)) {
        ids.add(id);
      }
    });
  }

  List<PlayerActionId> get _placed => {
        for (final ids in _layout.values) ...ids,
      }.toList();

  @override
  Widget build(BuildContext context) {
    final settings = AppSettingsController.instance;
    final wide = MediaQuery.sizeOf(context).width >= _wideBreakpoint;
    final compactChips = MediaQuery.sizeOf(context).width < _compactChipBreakpoint;
    final hasCustom = settings.hasCustomPlayerLayout;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            const Text("播放器布局"),
            if (wide) ...[
              const SizedBox(width: 20),
              Flexible(child: _buildSceneSwitcher(context)),
            ],
          ],
        ),
        actions: [
          IconButton(
            key: const ValueKey("player-layout-reset-all"),
            tooltip: "全部恢复默认",
            onPressed: hasCustom ? _resetAll : null,
            icon: const Icon(Icons.settings_backup_restore),
          ),
          IconButton(
            key: const ValueKey("player-layout-undo"),
            tooltip: "撤销",
            onPressed: _history.isEmpty ? null : _undo,
            icon: const Icon(Icons.undo),
          ),
          const SizedBox(width: 4),
          FilledButton(
            key: const ValueKey("player-layout-done"),
            onPressed: () => Get.back(),
            style: FilledButton.styleFrom(
              minimumSize: const Size(76, 38),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(19),
              ),
            ),
            child: const Text("完成"),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: Column(
        children: [
          if (!wide)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _buildSceneSwitcher(context),
              ),
            ),
          _buildLayoutScopeBar(context, wide),
          Expanded(
            child: AnimatedSwitcher(
              duration: _viewMotion,
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: _fadeSlide,
              layoutBuilder: _expandSwitcherLayout,
              child: KeyedSubtree(
                key: ValueKey(
                  "player-layout-editor-${_host.name}-${settings.playerLayoutIsScoped(_host)}",
                ),
                child: _buildEditor(context, wide, compactChips),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 切换条带/文字时的统一过渡：淡入 + 轻微上移，避免内容直接跳变。
  Widget _fadeSlide(Widget child, Animation<double> animation) {
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.02),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    );
  }

  /// AnimatedSwitcher 的默认 Stack 不强制铺满；编辑页的子视图靠 Expanded 撑开，
  /// 不铺满会在转场时缩成一团。
  Widget _expandSwitcherLayout(
    Widget? currentChild,
    List<Widget> previousChildren,
  ) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ...previousChildren,
        if (currentChild != null) currentChild,
      ],
    );
  }

  /// 作用域条：四个场景默认共享一份通用布局，需要时才把某个场景单独 fork 出来。
  Widget _buildLayoutScopeBar(BuildContext context, bool wide) {
    final settings = AppSettingsController.instance;
    final scoped = settings.playerLayoutIsScoped(_host);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        wide ? 16 : 12,
        wide ? 10 : 8,
        wide ? 16 : 12,
        0,
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Material(
            color: scheme.surfaceContainerHigh,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: AppStyle.radius12,
              side: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Row(
                children: [
                  Icon(
                    scoped ? Icons.call_split_outlined : Icons.dashboard_customize_outlined,
                    size: 18,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      scoped ? "「${playerLayoutHostTitle(_host)}」单独设置中，改动只影响这个场景" : "通用布局：在这里的改动同步到全部四个场景",
                      style: context.textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    key: const ValueKey("player-layout-scope"),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      minimumSize: const Size(0, 36),
                    ),
                    onPressed: _toggleScope,
                    child: Text(
                      scoped ? "恢复通用" : "为此场景单独设置",
                      maxLines: 1,
                      softWrap: false,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _toggleScope() async {
    final settings = AppSettingsController.instance;
    if (settings.playerLayoutIsScoped(_host)) {
      final confirmed = await Get.dialog<bool>(
        AlertDialog(
          title: const Text("恢复通用布局？"),
          content: Text(
            "「${playerLayoutHostTitle(_host)}」单独排的控制项会被丢弃，"
            "这个场景将重新使用通用布局。",
          ),
          actions: [
            TextButton(
              key: const ValueKey("player-layout-scope-cancel"),
              onPressed: () => Get.back(result: false),
              child: const Text("取消"),
            ),
            FilledButton(
              key: const ValueKey("player-layout-scope-confirm"),
              onPressed: () => Get.back(result: true),
              child: const Text("恢复通用"),
            ),
          ],
        ),
      );
      if (confirmed != true) {
        return;
      }
      settings.setPlayerLayoutScope(_host, scoped: false);
    } else {
      settings.setPlayerLayoutScope(_host, scoped: true);
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _focusedSlot = null;
      _history.clear();
      _load();
    });
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _syncSceneIndicator(),
    );
  }

  // ------------------------------------------------------------ 场景切换

  Widget _buildSceneSwitcher(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final indicator = _sceneIndicatorRect;
    return Container(
      height: 34,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Stack(
        key: _sceneTrackKey,
        children: [
          if (indicator != null)
            AnimatedPositioned(
              key: const ValueKey("player-layout-scene-indicator"),
              duration: _viewMotion,
              curve: Curves.easeOutCubic,
              left: indicator.left,
              top: indicator.top,
              width: indicator.width,
              height: indicator.height,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.primary,
                  // 与 34 高、17 圆角的外轨同心：内缩 3 后内高 28、内圆角 14。
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final host in kPlayerLayoutHostOrder) _buildSceneTab(context, host, scheme),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSceneTab(
    BuildContext context,
    PlayerHost host,
    ColorScheme scheme,
  ) {
    final selected = host == _host;
    final scoped = AppSettingsController.instance.playerLayoutIsScoped(host);
    final foreground = selected ? scheme.onPrimary : scheme.onSurfaceVariant;
    return Tooltip(
      message: playerLayoutHostTitle(host),
      child: GestureDetector(
        key: ValueKey("player-layout-scene-${host.name}"),
        behavior: HitTestBehavior.opaque,
        onTap: () => _switchHost(host),
        child: Container(
          key: _sceneTabKeys[host],
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          // 胶囊要等首帧测量后才出现；这一帧先由选中 tab 自己垫底色，避免闪一下。
          decoration: BoxDecoration(
            color: selected && _sceneIndicatorRect == null ? scheme.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: AnimatedDefaultTextStyle(
            duration: _stateMotion,
            curve: Curves.easeOut,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: foreground,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _sceneLabel(host),
                  maxLines: 1,
                  softWrap: false,
                ),
                if (scoped) ...[
                  const SizedBox(width: 3),
                  Icon(Icons.call_split, size: 12, color: foreground),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _sceneLabel(PlayerHost host) => switch (host) {
        PlayerHost.windowed => "窗口化",
        PlayerHost.fullscreen => "全屏",
        PlayerHost.smallWindow => "小窗",
        PlayerHost.tile => "多开",
      };

  // ------------------------------------------------------------ 编辑器

  Widget _buildEditor(BuildContext context, bool wide, bool compactChips) {
    final available = playerLayoutAvailableFor(
      _host,
      isTouch: !AppSettingsController.isDesktop,
      canSmallWindow: AppSettingsController.isDesktop || Platform.isAndroid,
    );
    final placed = _placed;
    final palette = [
      for (final id in available)
        if (!placed.contains(id)) id,
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final sideBySide = wide && _preferSideBySide(constraints.maxWidth, constraints.maxHeight);
        if (sideBySide) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _buildStage(context, compactChips)),
                const SizedBox(width: 16),
                SizedBox(
                  width: 300,
                  child: _buildPalettePanel(
                    context,
                    palette,
                    scrollable: true,
                    compactChips: compactChips,
                  ),
                ),
              ],
            ),
          );
        }
        final stackedPanelHeight = wide ? 260.0 : 230.0;
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Column(
            children: [
              Expanded(child: _buildStage(context, compactChips)),
              const SizedBox(height: 10),
              SizedBox(
                height: stackedPanelHeight,
                child: _buildPalettePanel(
                  context,
                  palette,
                  scrollable: true,
                  compactChips: compactChips,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 侧栏和画布并排只在「横向还有富余」时划算：窗口偏高时，16:9 预览会被
  /// 侧栏挤窄，下面剩一大片空。这里比较两种布局能给出的预览宽度，偏高就
  /// 切成上下结构，让预览用满宽度、素材面板落到下方。
  bool _preferSideBySide(double width, double height) {
    const sidePadding = 32.0;
    const gapAndPanel = 316.0;
    const stageChrome = 64.0;
    const stackedPanelBlock = 300.0; // 面板 260 + 间距与上下留白
    const stackedPadding = 24.0;
    double fitByHeight(double availableWidth, double availableHeight) {
      final byHeight = availableHeight * 16 / 9;
      return math.min(availableWidth, byHeight);
    }

    final sideWidth = fitByHeight(
      width - sidePadding - gapAndPanel,
      math.max(0, height - stageChrome),
    );
    final stackedWidth = fitByHeight(
      width - stackedPadding,
      math.max(0, height - stackedPanelBlock),
    );
    return sideWidth >= stackedWidth / 1.15;
  }

  /// 宽屏工作台：画布撑满剩余高度，预览贴顶，下方留白由点阵纹理承接；
  /// 右侧面板同样拉满高度，极端窗口下页面底部不会再露出大片裸背景。
  Widget _buildStage(BuildContext context, bool compactChips) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey("player-layout-stage"),
      decoration: BoxDecoration(
        borderRadius: AppStyle.radius16,
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.35),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.surfaceContainerLow.withValues(alpha: 0.9),
            scheme.surfaceContainerLowest,
          ],
        ),
      ),
      child: ClipRRect(
        borderRadius: AppStyle.radius16,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _LayoutStagePainter(
                  dotColor: scheme.onSurface.withValues(alpha: 0.035),
                  glowColor: scheme.primary.withValues(alpha: 0.08),
                ),
              ),
            ),
            Column(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: _buildAnimatedMock(
                      interactive: true,
                      compactChips: compactChips,
                      alignment: Alignment.topCenter,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                  child: _buildCanvasHint(context),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCanvasHint(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hintKey = ValueKey(_focusedSlot?.name ?? "idle");
    final text = _focusedSlot == null
        ? "点击分区选择落点 · 点击素材添加 · 拖拽可换位"
        : "点击素材添加到「${playerLayoutSlotTitle(_focusedSlot!)}」· 再次点击分区取消";
    return AnimatedSwitcher(
      duration: _stateMotion,
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: _fadeSlide,
      child: Container(
        key: hintKey,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.3),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lightbulb_outline, size: 14, color: scheme.primary),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                style: context.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 换场景时整块预览做一次淡入+轻微缩放；跟随/编辑的切换由外层 AnimatedSwitcher 管。
  Widget _buildAnimatedMock({
    required bool interactive,
    required bool compactChips,
    Alignment alignment = Alignment.center,
  }) {
    return AnimatedSwitcher(
      duration: _viewMotion,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween(begin: 0.985, end: 1.0).animate(animation),
            child: child,
          ),
        );
      },
      layoutBuilder: _expandSwitcherLayout,
      child: PlayerLayoutMockWindow(
        key: ValueKey("player-layout-mock-${_host.name}"),
        host: _host,
        layout: _layout,
        interactive: interactive,
        compact: compactChips,
        alignment: alignment,
        focusedSlot: interactive ? _focusedSlot : null,
        onFocusSlot: interactive ? (slot) => setState(() => _focusedSlot = slot) : null,
        onDrop: interactive ? _onDrop : null,
        onRemove: interactive ? _remove : null,
      ),
    );
  }

  Widget _buildTrash(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DragTarget<PlayerLayoutDragPayload>(
      key: const ValueKey("player-layout-trash"),
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (details) => _remove(details.data.id),
      builder: (context, candidates, rejected) {
        final hovering = candidates.isNotEmpty;
        return AnimatedContainer(
          duration: _stateMotion,
          curve: Curves.easeOut,
          height: 44,
          width: double.infinity,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: AppStyle.radius8,
            color: hovering ? scheme.errorContainer.withValues(alpha: 0.5) : Colors.transparent,
            // 边框宽度恒定 2px：只换颜色，悬停时面板不会抖一下。
            border: Border.all(
              color: hovering ? scheme.error : Colors.grey.withValues(alpha: 0.4),
              width: 2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSwitcher(
                duration: _stateMotion,
                child: Icon(
                  Icons.delete_outline,
                  key: ValueKey(hovering),
                  color: hovering ? scheme.error : Colors.grey,
                  size: 20,
                ),
              ),
              const SizedBox(width: 8),
              AnimatedSwitcher(
                duration: _stateMotion,
                child: Text(
                  hovering ? "松手移除" : "拖到这里移除",
                  key: ValueKey(hovering),
                  style: TextStyle(
                    color: hovering ? scheme.error : Colors.grey,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPalettePanel(
    BuildContext context,
    List<PlayerActionId> palette, {
    required bool scrollable,
    required bool compactChips,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final focused = _focusedSlot;
    final header = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(Icons.widgets_outlined, size: 16, color: scheme.primary),
            ),
            const SizedBox(width: 8),
            Text("控制项素材", style: context.textTheme.titleSmall),
            const Spacer(),
            if (palette.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  "${palette.length} 项",
                  style: context.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        AnimatedSwitcher(
          duration: _stateMotion,
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          transitionBuilder: _fadeSlide,
          child: Text(
            focused == null
                ? "点击快速添加，或拖进窗口精确摆放；把画面里的项拖回本面板即可移除，未上画面的项会收进「更多」。"
                : "已聚焦「${playerLayoutSlotTitle(focused)}」：点击素材将添加到这里；再次点击该区域可取消。",
            key: ValueKey(focused?.name ?? "palette-idle"),
            style: context.textTheme.bodySmall?.copyWith(color: Colors.grey),
          ),
        ),
      ],
    );
    final chips = AnimatedSwitcher(
      duration: _stateMotion,
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: _fadeSlide,
      child: palette.isEmpty
          ? Text(
              "已全部添加",
              key: const ValueKey("palette-empty"),
              style: context.textTheme.bodySmall?.copyWith(color: Colors.grey),
            )
          : KeyedSubtree(
              key: const ValueKey("palette-items"),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final id in palette) _buildPaletteItem(id, compactChips),
                ],
              ),
            ),
    );
    final footer = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        Divider(
          height: 1,
          color: scheme.outlineVariant.withValues(alpha: 0.4),
        ),
        const SizedBox(height: 10),
        // 垃圾桶与控制项素材合并：右侧这块本来就是「拿取/放回」的地方，
        // 不再在窗口下面单独占一条。
        _buildTrash(context),
        const SizedBox(height: 2),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            key: const ValueKey("player-layout-reset"),
            onPressed: _reset,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            icon: const Icon(Icons.restart_alt, size: 16),
            label: Text(
              AppSettingsController.instance.playerLayoutIsScoped(_host) ? "恢复本场景默认" : "恢复通用布局默认",
              maxLines: 1,
              softWrap: false,
            ),
          ),
        ),
      ],
    );
    return DragTarget<PlayerLayoutDragPayload>(
      key: const ValueKey("player-layout-palette-return"),
      // 只回收画面里拖出来的项；从托盘本身拖出去再放回来不算移除。
      onWillAcceptWithDetails: (details) => details.data.from != null,
      onAcceptWithDetails: (details) => _remove(details.data.id),
      builder: (context, candidates, rejected) {
        final returning = candidates.isNotEmpty;
        return AnimatedContainer(
          duration: _stateMotion,
          curve: Curves.easeOut,
          width: double.infinity,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: returning ? scheme.errorContainer.withValues(alpha: 0.16) : scheme.surfaceContainerHigh,
            borderRadius: AppStyle.radius12,
            // 边框宽度恒定 1px：只换颜色，悬停时面板不会抖一下。
            border: Border.all(
              color: returning ? scheme.error.withValues(alpha: 0.7) : scheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          child: Stack(
            children: [
              // 和画布同一种点阵，侧栏被拉高时空白不会像一块死色。
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _LayoutStagePainter(
                      dotColor: scheme.onSurface.withValues(alpha: 0.02),
                      glowColor: scheme.primary.withValues(alpha: 0.04),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                // 窄屏时素材区滚动，垃圾桶始终钉在面板底部，拖拽目标不会被滚走。
                child: Column(
                  mainAxisSize: scrollable ? MainAxisSize.max : MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    header,
                    const SizedBox(height: 12),
                    if (scrollable) Expanded(child: SingleChildScrollView(child: chips)) else chips,
                    footer,
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPaletteItem(PlayerActionId id, bool compactChips) {
    final chip = PlayerLayoutChip(id: id, compact: compactChips);
    final focused = _focusedSlot;
    final placeable = focused == null || _canDrop(focused, id);
    final message = focused == null
        ? switch (id) {
            PlayerActionId.title || PlayerActionId.back => "点击添加到左上角",
            PlayerActionId.more when hasTopCluster(_host) => "点击添加到右上角",
            PlayerActionId.more => "点击添加到右下角",
            _ => "点击添加，或拖进窗口",
          }
        : placeable
            ? "点击添加到「${playerLayoutSlotTitle(focused)}」"
            : _placementHint(focused, id);
    return KeyedSubtree(
      key: ValueKey("player-layout-palette-${id.name}"),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: _enterMotion,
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
        child: AnimatedOpacity(
          duration: _stateMotion,
          // 聚焦区放不进去的项压暗：点它只会给出提示，不会悄悄落到别处。
          opacity: placeable ? 1 : 0.38,
          child: Tooltip(
            message: message,
            child: InkWell(
              borderRadius: AppStyle.radius8,
              onTap: () => _quickAdd(id),
              child: playerLayoutDraggable(
                id: id,
                compact: compactChips,
                child: chip,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 画布底纹：一层很淡的主色光晕 + 点阵，让宽屏下的剩余高度有「工作台」质感。
class _LayoutStagePainter extends CustomPainter {
  const _LayoutStagePainter({required this.dotColor, required this.glowColor});

  final Color dotColor;
  final Color glowColor;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final glow = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, -0.45),
        radius: 1.15,
        colors: [glowColor, glowColor.withValues(alpha: 0)],
      ).createShader(bounds);
    canvas.drawRect(bounds, glow);

    final dot = Paint()..color = dotColor;
    const step = 22.0;
    for (double y = step / 2; y < size.height; y += step) {
      for (double x = step / 2; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_LayoutStagePainter oldDelegate) =>
      oldDelegate.dotColor != dotColor || oldDelegate.glowColor != glowColor;
}
