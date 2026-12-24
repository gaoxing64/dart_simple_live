/// 四个宿主共用的动作清单和空间预算。
library;

import 'package:flutter/foundation.dart' show immutable;

enum PlayerHost { windowed, fullscreen, smallWindow, tile }

enum PlayerLayoutSlot { topLeft, topRight, barLeft, barRight }

enum PlayerActionId {
  /// 播放 / 暂停。条带最左那颗，与键盘 `Space` 同一语义（见
  /// `PlayerShortcut.playPause`）：图标随 `playingState` 翻面。
  playPause,
  refresh,

  /// 保留给快捷键与旧布局迁移的内部动作，不再作为独立 OSD 控件展示。
  danmakuToggle,

  /// 弹幕设置入口；前台面板内同时提供当前窗格的弹幕开关。
  danmakuSettings,
  volume,

  /// 触屏专用的「静音这一路」：触屏音量颗点击＝弹滑条（没有 hover），静音这个
  /// 动作就没了入口 —— 收进 `⋮` 这一行补回来。桌面音量颗点击仍是静音，不需要它。
  muteTile,

  /// 清晰度与线路合并入口。
  quality,

  /// 旧版线路入口，仅用于旧配置迁移。
  line,
  screenshot,
  record,
  pick,
  scale,
  smallWindow,
  fullscreenToggle,
  share,
  copyUrl,
  openApp,
  debugInfo,
  autoExit,

  /// 左上角的**播放标题**。它不是可派发动作，也不进 `_kAllActions` / `⋮`：
  /// 只在 `PlayerActionLayout.topLeft` 里出现，渲染成 `标题 - 主播名`。
  title,

  back,

  more,
}

enum PlayerActionTier {
  core,

  /// 宽度够才平铺，否则沉进 `⋮`
  whenFits,

  /// 恒在 `⋮` 里
  menuOnly,
}

/// 一条动作的「存在性」声明：是什么、占多宽、在哪一簇、放顶栏还是底栏。
///
/// 「此刻平铺还是收进 `⋮`」不写在字段里——那是 `_tierFor` 按宿主现算的内部判断
/// （见 `resolvePlayerActions`）。刻意不设 `tier` 字段：清单里写死的 `tier` 会被
/// `_tierFor` 的结果覆盖，两处各说各话；改清单那行只是静默无效的 no-op。
class PlayerAction {
  const PlayerAction({
    required this.id,
    required this.title,
    this.slotWidth = 40,
    this.placeInTopBar = false,
    this.rightSide = false,
  });

  final PlayerActionId id;
  final String title;

  /// 平铺时占的宽度预算：图标按钮 40，文字按钮（清晰度／线路）56。
  final double slotWidth;

  final bool placeInTopBar;

  /// 条带内的左右簇：false 跟「刷新／弹幕」同侧，true 跟「音量／全屏」同侧。
  final bool rightSide;
}

/// 判断该宿主的清单类弹层使用右侧面板还是底部抽屉。
///
/// 桌面端全屏/小窗/多开格子使用右侧面板；窗口化（右侧已有聊天栏）与触屏设备一律使用底部抽屉。
bool usesRightPanelSurface(PlayerHost host, {required bool isDesktop}) =>
    isDesktop && playerHostSpec(host).usesRightPanelOnDesktop;

class PlayerActionLayout {
  const PlayerActionLayout({
    required this.topBar,
    required this.bar,
    required this.all,
    required this.overflow,
    this.topLeft = const [],
    this.showMore = true,
  });

  final List<PlayerAction> topLeft;

  final List<PlayerAction> topBar;

  /// 底栏平铺的控件。
  final List<PlayerAction> bar;

  /// 当前场景还要不要画「更多」。用户把 `more` 从布局里移除后为 false：
  /// 此时没放进控制条的动作也不再有入口（编辑器会先警告）。
  final bool showMore;

  /// 此刻**在场**的全部动作（顶簇 + 底栏 + 被收纳的），按 `_kAllActions` 的声明顺序。
  ///
  /// 窗口化宿主 OSD 的 `⋮` 要的就是这一份：它是那个场景唯一的完整入口，不受条带
  /// 宽度约束。顺序单独存一份而不是 `[...topBar, ...bar, ...overflow]` 现拼——那样
  /// 拼出来是「三簇顺序拼接」，与条带里的声明顺序不一致，同一个动作在两个菜单里
  /// 会换个位置出现。
  final List<PlayerAction> all;
  final List<PlayerAction> overflow;

  bool get hasOverflow => overflow.isNotEmpty;
}

const double kOverflowButtonWidth = 40;

/// 声明顺序＝条带里的显示顺序（左簇 → 右簇，`⋮` 恒在最右）。
///
/// 清单只携带「存在性」字段，不写 tier：某个动作此刻是平铺还是进 `⋮`，一律由
/// `_tierFor` 按宿主现算（`PlayerAction` 也没有 tier 字段可读），保持单一真相源。
const List<PlayerAction> _kAllActions = [
  // 播放/暂停在刷新之前：它是条带最左那颗，刷新原先占的就是这个位置。
  PlayerAction(
    id: PlayerActionId.playPause,
    title: "播放/暂停",
  ),
  PlayerAction(
    id: PlayerActionId.refresh,
    title: "刷新",
  ),
  PlayerAction(
    id: PlayerActionId.danmakuSettings,
    title: "弹幕设置",
  ),
  PlayerAction(
    id: PlayerActionId.screenshot,
    title: "截图",
    placeInTopBar: true,
  ),
  PlayerAction(
    id: PlayerActionId.record,
    title: "录制",
    placeInTopBar: true,
  ),
  PlayerAction(
    id: PlayerActionId.pick,
    title: "换台",
    placeInTopBar: true,
  ),
  PlayerAction(
    id: PlayerActionId.volume,
    title: "音量",
    rightSide: true,
  ),
  // 触屏格子的「静音这一路」。`_available` 让它只在 `tile + 触屏` 在场，`_tierFor` 的
  // tile 分支默认档就是 menuOnly，所以它永远只出现在 `⋮` 里，不占胶囊那 224px 的宽度预算。
  PlayerAction(
    id: PlayerActionId.muteTile,
    title: "静音这一路",
  ),
  PlayerAction(
    id: PlayerActionId.quality,
    title: "清晰度与线路",
    slotWidth: 80,
    rightSide: true,
  ),
  PlayerAction(
    id: PlayerActionId.scale,
    title: "画面尺寸",
    // 与音量／清晰度／线路同侧：都是「画面怎么显示」的旋钮，放在一起找得到。
    rightSide: true,
  ),
  PlayerAction(
    id: PlayerActionId.smallWindow,
    title: "小窗播放",
    placeInTopBar: true,
    rightSide: true,
  ),
  PlayerAction(
    id: PlayerActionId.fullscreenToggle,
    title: "全屏",
    rightSide: true,
  ),
  PlayerAction(
    id: PlayerActionId.debugInfo,
    title: "播放信息",
  ),
  PlayerAction(
    id: PlayerActionId.autoExit,
    title: "定时关闭",
  ),
  PlayerAction(
    id: PlayerActionId.share,
    title: "分享直播间",
  ),
  PlayerAction(
    id: PlayerActionId.copyUrl,
    title: "复制链接",
  ),
  PlayerAction(
    id: PlayerActionId.openApp,
    title: "APP 中打开",
  ),
];

/// 左上角标题项。**不在 [_kAllActions] 里**：它没有「动作」，也不该进 `⋮` 或宽度预算，
/// 只在布局的 `topLeft` 槽位里出现。
const PlayerAction kPlayerTitleAction = PlayerAction(
  id: PlayerActionId.title,
  title: "直播间标题",
  slotWidth: 0,
);

const PlayerAction kPlayerBackAction = PlayerAction(
  id: PlayerActionId.back,
  title: "返回",
  slotWidth: 0,
);

/// 占位用的「更多」项。真正的按钮由 renderer 按 [PlayerActionLayout.showMore] 画，
/// 这个常量只负责给编辑器/默认布局一个可拖拽的 id。
const PlayerAction kPlayerMoreAction = PlayerAction(
  id: PlayerActionId.more,
  title: "更多",
  slotWidth: 0,
);

@immutable
class PlayerHostSpec {
  const PlayerHostSpec({
    required this.showsTitleByDefault,
    required this.usesRightPanelOnDesktop,
    required this.compact,
    required this.coreActions,
  });

  /// 左上角默认画不画标题。
  final bool showsTitleByDefault;

  /// 桌面端清单类弹层用右侧面板还是底部抽屉。
  final bool usesRightPanelOnDesktop;

  /// 紧凑宿主（小窗、格子）：非 [coreActions] 一律进 `⋮`，没有 whenFits 档。
  final bool compact;

  /// 空间不足时优先保留的动作。
  final Set<PlayerActionId> coreActions;
}

const Map<PlayerHost, PlayerHostSpec> kPlayerHostSpecs = {
  PlayerHost.windowed: PlayerHostSpec(
    showsTitleByDefault: false,
    usesRightPanelOnDesktop: false,
    compact: false,
    coreActions: {
      PlayerActionId.playPause,
      PlayerActionId.refresh,
      PlayerActionId.danmakuSettings,
      PlayerActionId.pick,
      PlayerActionId.volume,
      PlayerActionId.fullscreenToggle,
    },
  ),
  PlayerHost.fullscreen: PlayerHostSpec(
    showsTitleByDefault: true,
    usesRightPanelOnDesktop: true,
    compact: false,
    coreActions: {
      PlayerActionId.playPause,
      PlayerActionId.refresh,
      PlayerActionId.danmakuSettings,
      PlayerActionId.pick,
      PlayerActionId.volume,
      PlayerActionId.fullscreenToggle,
    },
  ),
  PlayerHost.smallWindow: PlayerHostSpec(
    showsTitleByDefault: false,
    usesRightPanelOnDesktop: true,
    compact: true,
    coreActions: {
      PlayerActionId.smallWindow,
      PlayerActionId.fullscreenToggle,
      PlayerActionId.danmakuSettings,
      PlayerActionId.volume,
      PlayerActionId.scale,
    },
  ),
  PlayerHost.tile: PlayerHostSpec(
    showsTitleByDefault: false,
    usesRightPanelOnDesktop: true,
    compact: true,
    coreActions: {
      PlayerActionId.danmakuSettings,
      PlayerActionId.volume,
      PlayerActionId.pick,
      PlayerActionId.scale,
      PlayerActionId.playPause,
    },
  ),
};

PlayerHostSpec playerHostSpec(PlayerHost host) => kPlayerHostSpecs[host]!;

/// 有顶栏的宿主才有的 whenFits 档；紧凑宿主不看这份名单。
const Set<PlayerActionId> kPlayerWhenFitsActions = {
  PlayerActionId.screenshot,
  PlayerActionId.record,
  PlayerActionId.quality,
  PlayerActionId.scale,
  PlayerActionId.smallWindow,
};

/// 只在列出的宿主在场的动作；没列出的默认四宿主都提供。
///
/// 运行时条件（清晰度有没有、有没有系统小窗…）仍在
/// [isPlayerActionAvailable] 里判，这里只收拢「按宿主定死」的那部分。
const Map<PlayerActionId, Set<PlayerHost>> kPlayerActionHosts = {
  PlayerActionId.danmakuToggle: {},
  PlayerActionId.line: {},
  PlayerActionId.pick: {PlayerHost.fullscreen, PlayerHost.tile},
  PlayerActionId.muteTile: {PlayerHost.tile},
  PlayerActionId.smallWindow: {
    PlayerHost.windowed,
    PlayerHost.fullscreen,
    PlayerHost.smallWindow,
  },
  PlayerActionId.title: {PlayerHost.windowed, PlayerHost.fullscreen},
};

/// 标题在该宿主是否默认显示（全屏默认显示，窗口化默认隐藏）。
bool playerTitleDefaultFor(PlayerHost host) => playerHostSpec(host).showsTitleByDefault;

/// 动作 id → 中文名。设置页、编辑器行与 `⋮` 抽屉共用同一份文案。
String playerActionTitle(PlayerActionId id) => _kActionTitles[id] ?? id.name;

/// 编辑器里点击「控制项素材」时的推荐落点。
///
PlayerLayoutSlot playerLayoutRecommendedSlot(PlayerHost host, PlayerActionId id) {
  if (id == PlayerActionId.title || id == PlayerActionId.back) {
    return PlayerLayoutSlot.topLeft;
  }
  if (id == PlayerActionId.more) {
    return PlayerLayoutSlot.topRight;
  }
  PlayerAction? action;
  for (final candidate in _kAllActions) {
    if (candidate.id == id) {
      action = candidate;
      break;
    }
  }
  if (action == null) {
    return PlayerLayoutSlot.barRight;
  }
  if (action.placeInTopBar) {
    return PlayerLayoutSlot.topRight;
  }
  if (action.rightSide) {
    return PlayerLayoutSlot.barRight;
  }
  return PlayerLayoutSlot.barLeft;
}

final Map<PlayerActionId, String> _kActionTitles = {
  for (final action in _kAllActions) action.id: action.title,
  PlayerActionId.danmakuToggle: "弹幕开关",
  PlayerActionId.line: "线路",
  PlayerActionId.title: kPlayerTitleAction.title,
  PlayerActionId.back: kPlayerBackAction.title,
  PlayerActionId.more: kPlayerMoreAction.title,
};

/// 编辑器与播放器共用能力判定，触屏多开额外提供独立静音。
bool isPlayerActionAvailable(
  PlayerActionId id,
  PlayerHost host, {
  required bool hasQuality,
  required bool hasLine,
  required bool isTouch,
  bool canSmallWindow = true,
}) {
  final allowedHosts = kPlayerActionHosts[id];
  if (allowedHosts != null && !allowedHosts.contains(host)) {
    return false;
  }
  return switch (id) {
    PlayerActionId.muteTile => isTouch,
    PlayerActionId.quality => hasQuality || hasLine,
    PlayerActionId.line => false,
    PlayerActionId.smallWindow => canSmallWindow,
    _ => true,
  };
}

PlayerActionTier _tierFor(
  PlayerActionId id,
  PlayerHost host, {
  required bool isVertical,
}) {
  final spec = playerHostSpec(host);
  // 竖屏主播原先是直接 Offstage 掉清晰度/线路，现在降级进 ⋮。只有有顶栏的
  // 宿主有 whenFits 档，紧凑宿主本来就把它们收进 ⋮ 了。
  if (!spec.compact && isVertical && id == PlayerActionId.quality) {
    return PlayerActionTier.menuOnly;
  }
  // core 是「宽度再窄也留在条带里」的底线：格子的胶囊只放得下 5 颗 chrome，
  // 小窗几百 px 也不开右侧抽屉；两处名单都写在 [kPlayerHostSpecs] 里。
  if (spec.coreActions.contains(id)) {
    return PlayerActionTier.core;
  }
  if (!spec.compact && kPlayerWhenFitsActions.contains(id)) {
    return PlayerActionTier.whenFits;
  }
  return PlayerActionTier.menuOnly;
}

/// 统一解析默认与自定义布局。每行独立收纳，宽度与实际命中区域一致。
PlayerActionLayout resolvePlayerActions({
  required PlayerHost host,
  required double availableWidth,
  bool isVertical = false,
  bool hasQuality = true,
  bool hasLine = true,
  bool isTouch = false,
  bool canSmallWindow = true,
  double buttonWidth = kOverflowButtonWidth,
  double labelWidth = 56,
  Map<PlayerLayoutSlot, List<PlayerActionId>>? customLayout,
}) {
  final available = <PlayerActionId, PlayerAction>{
    for (final action in _kAllActions)
      if (isPlayerActionAvailable(action.id, host,
          hasQuality: hasQuality, hasLine: hasLine, isTouch: isTouch, canSmallWindow: canSmallWindow))
        action.id: action,
  };
  final slots = customLayout ??
      {
        PlayerLayoutSlot.topLeft: [
          PlayerActionId.back,
          if (playerTitleDefaultFor(host)) PlayerActionId.title,
        ],
        for (final slot in PlayerLayoutSlot.values.skip(1))
          slot: [
            for (final action in available.values)
              if (_tierFor(action.id, host, isVertical: isVertical) != PlayerActionTier.menuOnly &&
                  playerLayoutRecommendedSlot(host, action.id) == slot)
                action.id,
            if (slot == PlayerLayoutSlot.topRight) PlayerActionId.more,
          ],
      };
  final topLeft = <PlayerAction>[
    for (final id in (slots[PlayerLayoutSlot.topLeft] ?? <PlayerActionId>[]).toSet())
      if (id == PlayerActionId.back)
        kPlayerBackAction
      else if (id == PlayerActionId.title && kPlayerActionHosts[id]!.contains(host))
        kPlayerTitleAction,
  ];
  final showMore = slots[PlayerLayoutSlot.topRight]?.contains(PlayerActionId.more) ?? false;
  final seen = <PlayerActionId>{};
  List<PlayerAction> take(PlayerLayoutSlot slot) {
    final items = <PlayerAction>[];
    for (final id in slots[slot] ?? const <PlayerActionId>[]) {
      final action = available[id];
      if (action == null || !seen.add(id)) continue;
      items.add(PlayerAction(
          id: id,
          title: action.title,
          placeInTopBar: slot == PlayerLayoutSlot.topRight,
          rightSide: slot == PlayerLayoutSlot.barRight,
          slotWidth: id == PlayerActionId.quality ? labelWidth : buttonWidth));
    }
    return items;
  }

  final top = take(PlayerLayoutSlot.topRight);
  final bottom = [...take(PlayerLayoutSlot.barLeft), ...take(PlayerLayoutSlot.barRight)];
  int priority(PlayerAction action) => switch (action.id) {
        PlayerActionId.volume => 4, // 音量滑块必须锚定在画面上。
        PlayerActionId.playPause || PlayerActionId.fullscreenToggle => 3,
        _ when playerHostSpec(host).coreActions.contains(action.id) => 2,
        _ => 1,
      };
  void fit(List<PlayerAction> row, double budget) {
    if (!showMore) return; // 由区域横向滚动兜底。
    var used = row.fold<double>(0, (w, a) => w + a.slotWidth);
    while (used > budget && row.isNotEmpty) {
      var index = row.length - 1;
      for (var i = index - 1; i >= 0; i--) {
        if (priority(row[i]) < priority(row[index])) index = i;
      }
      if (row[index].id == PlayerActionId.volume) break;
      final removed = row.removeAt(index);
      seen.remove(removed.id);
      used -= removed.slotWidth;
    }
  }

  final hasBack = topLeft.contains(kPlayerBackAction);
  fit(top, availableWidth - (hasBack ? buttonWidth : 0) - (showMore ? buttonWidth : 0));
  fit(bottom, availableWidth);
  return PlayerActionLayout(
    topLeft: topLeft,
    topBar: top,
    bar: bottom,
    showMore: showMore,
    all: available.values.toList(),
    overflow: [
      for (final action in available.values)
        if (!seen.contains(action.id)) action
    ],
  );
}
