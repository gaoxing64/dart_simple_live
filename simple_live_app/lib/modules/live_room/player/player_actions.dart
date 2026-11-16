/// 播放覆盖层的动作清单：这个宿主此刻该有哪些动作、哪些平铺、哪些收进 `⋮`。
///
/// 之所以抽成纯函数：窗口化／全屏／小窗／多开格原先是三套各自硬编码的 `Row`
/// （`player_controls.dart` 的 `buildFullControls` / `buildControls` 与
/// `multi_play_tile.dart` 的两个胶囊），同一个动作在四处有有无、语义还打架。
/// 清单同源之后，「一致」变成可以断言的性质（见 `test/player_action_set_test.dart`）。
///
/// 模型只决定「哪些、在哪」：图标与按下行为归 renderer——弹幕开关用的是 asset
/// `ImageIcon`、清晰度用的是文字按钮，形态本来就不一律，硬塞进数据类只会更难懂。
/// 桌面与移动端**单画面**都走这套模型（移动端只是手势层仍是自己的那一套）；
/// 窗口化宿主 OSD 的 `⋮` 列的是 `layout.all`——页级 AppBar 那颗「更多」已并入这里。
library;

import 'package:flutter/foundation.dart' show immutable;

enum PlayerHost { windowed, fullscreen, smallWindow, tile }

/// 自定义布局里的一簇落点。
///
/// 有顶栏的宿主（窗口化／全屏）有左上、右上两簇：左上放**返回键与播放标题**
/// （[topLeft]），右上放普通动作与 `⋮`（[topRight]）。没有顶栏的宿主（小窗／格子）
/// 把 [topRight] 并进 [barRight]、丢弃 [topLeft]（返回/标题在胶囊里没有意义）。
/// 底栏永远按左右两簇排。
enum PlayerLayoutSlot { topLeft, topRight, barLeft, barRight }

enum PlayerActionId {
  /// 播放 / 暂停。条带最左那颗，与键盘 `Space` 同一语义（见
  /// `PlayerShortcut.playPause`）：图标随 `playingState` 翻面。
  playPause,
  refresh,
  danmakuToggle,
  danmakuSettings,
  volume,

  /// 触屏专用的「静音这一路」：触屏音量颗点击＝弹滑条（没有 hover），静音这个
  /// 动作就没了入口 —— 收进 `⋮` 这一行补回来。桌面音量颗点击仍是静音，不需要它。
  muteTile,
  quality,
  line,
  screenshot,
  pick,
  scale,
  smallWindow,
  fullscreenToggle,
  closeTile,
  share,
  copyUrl,
  openApp,
  debugInfo,
  autoExit,

  /// 左上角的**播放标题**。它不是可派发动作，也不进 `_kAllActions` / `⋮`：
  /// 只在 `PlayerActionLayout.topLeft` 里出现，渲染成 `标题 - 主播名`。
  title,

  /// 左上角的**返回/退出全屏**。仅全屏可用的结构项，和标题一样不派发、不进 `⋮`，
  /// 但可以被用户从布局里移除。
  back,

  /// 「更多」按钮本身。它不派发动作，菜单内容＝当前场景没放进控制条的动作；
  /// 放在哪个右簇由宿主的顶栏能力决定（有顶栏在右上，没有则在右下）。
  more,
}

enum PlayerActionTier {
  /// 宽度再窄也留在条带里（播放/暂停／音量／弹幕／全屏／刷新这几个是「这条带还在」的底线）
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

  /// 放在视频区**右上角那一簇**还是底栏（作者 2026-10-03 定：截图／小窗／更多在右上，
  /// 与改造前一致；换台也在这簇，但它只在全屏在场，见 `_available` 的 pick 分支。
  /// 底栏只留刷新·弹幕·弹幕设置·音量·清晰度·线路·全屏）。
  /// 只对 [`hasTopCluster`] 为真的宿主有效——小窗几百 px、格子嵌在画面里，
  /// 两者都没有顶栏可放，这几件照样留在各自的底栏／胶囊里。
  final bool placeInTopBar;

  /// 条带内的左右簇：false 跟「刷新／弹幕」同侧，true 跟「音量／全屏」同侧。
  final bool rightSide;
}

/// 这个宿主有没有「右上角那一簇」可放。
///
/// 一处定义，两处问它：resolver 决定带 `placeInTopBar` 的件落到哪个清单，
/// renderer 决定 `⋮` 画在哪一簇——两边各判一次就会出现「件在 topBar 里、`⋮`
/// 却在底栏」这种两头都找不到入口的组合。
bool hasTopCluster(PlayerHost host) => playerHostSpec(host).hasTopBar;

/// 这个宿主的清单类弹层用**右侧面板**还是**底部抽屉**。
///
/// 判据是宿主，不是「这是不是一份清单」——改造前就是这个口径，作者 2026-10-04 手测后
/// 定回来：窗口化那条（旧 `buildControls`）的清晰度／线路／弹幕设置全落底部抽屉，
/// 同名动作在全屏（旧 `buildFullControls`）里开的才是右侧面板。
/// 窗口化右侧本来就站着聊天／SC／关注那一栏，再来一块 400 宽的面板会把它整个盖掉。
///
/// 小窗与格子留右侧面板：小窗在改造前复用的正是全屏那一套；格子是浮在画面上的胶囊，
/// 底部抽屉会横切另外几路的画面。
/// **触屏（[isDesktop] 为 false）一律底部抽屉**：手机竖屏只有 ~360 逻辑像素宽，
/// `showRightDialog` 那 320~400 宽的面板根本放不下，多开的格子只能从下面升起来。
/// 移动端单画面接上共用 renderer 之后也走这条判据（四宿主全落底部抽屉）。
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

  /// 左上角那一簇：放**播放标题 / 返回**（见 [kPlayerTitleAction]、
  /// [kPlayerBackAction]）。全屏默认两者都有；窗口化默认空。
  final List<PlayerAction> topLeft;

  /// 右上角那一簇（`⋮` 也归它，见 [hasTopCluster]）。无顶栏的宿主恒空。
  final List<PlayerAction> topBar;

  /// 底栏／格子胶囊里平铺的件。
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

  /// 有没有被收纳的项。
  ///
  /// 现在只被 `test/player_action_set_test.dart` 的收纳断言使用——renderer 那颗 `⋮`
  /// 的可见性问的是「抽屉里到底有几行」（`actionableMenuItems`，见
  /// `player_action_views.dart`），和「overflow 非空」是两个问题。**不要当死代码删**：
  /// 它是测试表达「沉下去的东西还在」这语义的入口。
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
    id: PlayerActionId.danmakuToggle,
    title: "弹幕",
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
    // ⚠️ title 写「切换清晰度」而不是「清晰度」：这个 title 只在 `⋮` 抽屉里
    // 露出来（条带上这两颗是文字按钮，画的是当前清晰度/线路名，见 buildPlayerActionItem），
    // 而点开的那两个弹层标题本来就叫「切换清晰度」/「切换线路」。清单同源之后两处共用
    // 同一个 title，取用户熟悉已久的那份措辞，不让「合流」顺手把菜单文案改短。
    title: "切换清晰度",
    slotWidth: 56,
    rightSide: true,
  ),
  PlayerAction(
    id: PlayerActionId.line,
    title: "切换线路",
    slotWidth: 56,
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
  // 关闭排在最右簇末尾：今天 `multi_play_tile` 的胶囊里「关闭这一路」就在「更多」
  // 之后、整条最右；声明顺序＝输出顺序，Task 9 接线才接得住这颗。
  PlayerAction(
    id: PlayerActionId.closeTile,
    title: "关闭这一路",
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

/// 左上角返回键。与标题同类：结构项，不进 `⋮` / 宽度预算。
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

/// 四个宿主的**能力与默认密度**：一处声明，替代散落在 resolver、可用性判定、
/// 弹层形态与槽位定义里的 `host == xxx`。
///
/// 宿主之间真正的差异只有两件事：有没有顶栏（决定槽位拓扑是四簇还是两簇），
/// 以及默认平铺几件（决定 `⋮` 从哪儿开始收）。动作全集、落点规则、渲染路径
/// 四个宿主完全共用，所以不再为每个宿主维护一份骨架。
@immutable
class PlayerHostSpec {
  const PlayerHostSpec({
    required this.hasTopBar,
    required this.showsTitleByDefault,
    required this.usesRightPanelOnDesktop,
    required this.compact,
    required this.coreActions,
  });

  /// 有没有左上角/右上角那一簇。没有的宿主把右上并进右下、丢掉左上。
  final bool hasTopBar;

  /// 左上角默认画不画标题。
  final bool showsTitleByDefault;

  /// 桌面端清单类弹层用右侧面板还是底部抽屉。
  final bool usesRightPanelOnDesktop;

  /// 紧凑宿主（小窗、格子）：非 [coreActions] 一律进 `⋮`，没有 whenFits 档。
  final bool compact;

  /// 宽度再窄也留在条带上的动作。
  final Set<PlayerActionId> coreActions;
}

const Map<PlayerHost, PlayerHostSpec> kPlayerHostSpecs = {
  PlayerHost.windowed: PlayerHostSpec(
    hasTopBar: true,
    showsTitleByDefault: false,
    usesRightPanelOnDesktop: false,
    compact: false,
    coreActions: {
      PlayerActionId.playPause,
      PlayerActionId.refresh,
      PlayerActionId.danmakuToggle,
      PlayerActionId.pick,
      PlayerActionId.volume,
      PlayerActionId.fullscreenToggle,
    },
  ),
  PlayerHost.fullscreen: PlayerHostSpec(
    hasTopBar: true,
    showsTitleByDefault: true,
    usesRightPanelOnDesktop: true,
    compact: false,
    coreActions: {
      PlayerActionId.playPause,
      PlayerActionId.refresh,
      PlayerActionId.danmakuToggle,
      PlayerActionId.pick,
      PlayerActionId.volume,
      PlayerActionId.fullscreenToggle,
    },
  ),
  PlayerHost.smallWindow: PlayerHostSpec(
    hasTopBar: false,
    showsTitleByDefault: false,
    usesRightPanelOnDesktop: true,
    compact: true,
    coreActions: {
      PlayerActionId.smallWindow,
      PlayerActionId.fullscreenToggle,
      PlayerActionId.danmakuToggle,
      PlayerActionId.volume,
      PlayerActionId.scale,
    },
  ),
  PlayerHost.tile: PlayerHostSpec(
    hasTopBar: false,
    showsTitleByDefault: false,
    usesRightPanelOnDesktop: true,
    compact: true,
    coreActions: {
      PlayerActionId.danmakuToggle,
      PlayerActionId.volume,
      PlayerActionId.pick,
      PlayerActionId.scale,
      PlayerActionId.closeTile,
    },
  ),
};

PlayerHostSpec playerHostSpec(PlayerHost host) => kPlayerHostSpecs[host]!;

/// 有顶栏的宿主才有的 whenFits 档；紧凑宿主不看这份名单。
const Set<PlayerActionId> kPlayerWhenFitsActions = {
  PlayerActionId.danmakuSettings,
  PlayerActionId.screenshot,
  PlayerActionId.quality,
  PlayerActionId.line,
  PlayerActionId.scale,
  PlayerActionId.smallWindow,
};

/// 只在列出的宿主在场的动作；没列出的默认四宿主都提供。
///
/// 运行时条件（清晰度有没有、这一格能不能关、有没有系统小窗…）仍在
/// [isPlayerActionAvailable] 里判，这里只收拢「按宿主定死」的那部分。
const Map<PlayerActionId, Set<PlayerHost>> kPlayerActionHosts = {
  PlayerActionId.pick: {PlayerHost.fullscreen, PlayerHost.tile},
  PlayerActionId.closeTile: {PlayerHost.tile},
  PlayerActionId.muteTile: {PlayerHost.tile},
  PlayerActionId.smallWindow: {
    PlayerHost.windowed,
    PlayerHost.fullscreen,
    PlayerHost.smallWindow,
  },
  PlayerActionId.title: {PlayerHost.windowed, PlayerHost.fullscreen},
  PlayerActionId.back: {PlayerHost.fullscreen},
};

/// 标题在这个宿主是否默认显示：全屏沿用改造前一直显示标题的行为；窗口化默认不占
/// 左上角，用户想加再加。
bool playerTitleDefaultFor(PlayerHost host) => playerHostSpec(host).showsTitleByDefault;

/// 动作 id → 中文名。设置页、编辑器行与 `⋮` 抽屉共用同一份文案。
String playerActionTitle(PlayerActionId id) => _kActionTitles[id] ?? id.name;

/// 编辑器里点击「控制项素材」时的推荐落点。
///
/// 只是快捷添加的默认值，拖拽仍可放到任意合法区域：标题固定左上；有顶栏的宿主里
/// 原本就放右上簇的动作进右上；其余的窗口级动作（右侧/原本顶栏）放右下，其余左下。
PlayerLayoutSlot playerLayoutRecommendedSlot(PlayerHost host, PlayerActionId id) {
  if (id == PlayerActionId.title || id == PlayerActionId.back) {
    return PlayerLayoutSlot.topLeft;
  }
  if (id == PlayerActionId.more) {
    return hasTopCluster(host) ? PlayerLayoutSlot.topRight : PlayerLayoutSlot.barRight;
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
  if (hasTopCluster(host) && action.placeInTopBar) {
    return PlayerLayoutSlot.topRight;
  }
  if (action.rightSide || action.placeInTopBar) {
    return PlayerLayoutSlot.barRight;
  }
  return PlayerLayoutSlot.barLeft;
}

final Map<PlayerActionId, String> _kActionTitles = {
  for (final action in _kAllActions) action.id: action.title,
  PlayerActionId.title: kPlayerTitleAction.title,
  PlayerActionId.back: kPlayerBackAction.title,
  PlayerActionId.more: kPlayerMoreAction.title,
};

/// 该动作在这个宿主是否存在（不是「是否平铺」，那由 `_tierFor` 现算）。
///
/// [isTouch] 只有格子宿主用得上：触屏上音量颗的点击被改成「弹滑条」（没 hover 可用），
/// 静音这个动作需要另一个入口，见 [PlayerActionId.muteTile]。
///
/// 设置页的「可添加控制项」也问它（传 `hasQuality/hasLine = true`、格子传
/// `canCloseTile/isTouch = true` 取全集）：两处各写一份「这个宿主有没有这项」，
/// 迟早会出现「编辑器里能加、条带上却不画」的孤儿配置。
bool isPlayerActionAvailable(
  PlayerActionId id,
  PlayerHost host, {
  required bool canCloseTile,
  required bool hasQuality,
  required bool hasLine,
  required bool isTouch,
  bool canSmallWindow = true,
}) {
  // 按宿主定死的那部分查白名单：换台只进全屏/格子、返回只在全屏、
  // 标题只在有顶栏的宿主、关闭/静音只在格子、小窗按钮不进格子。
  final allowedHosts = kPlayerActionHosts[id];
  if (allowedHosts != null && !allowedHosts.contains(host)) {
    return false;
  }
  // 剩下的都是运行时条件：清晰度/线路有没有、这一格能不能关、
  // 有没有系统小窗（iOS 的 `enablePIP` 是空实现，不摆点了没反应的按钮）、
  // 以及触屏格子需不需要「静音这一路」这个补位动作。
  return switch (id) {
    PlayerActionId.closeTile => canCloseTile,
    PlayerActionId.muteTile => isTouch,
    PlayerActionId.quality => hasQuality,
    PlayerActionId.line => hasLine,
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
  if (!spec.compact &&
      isVertical &&
      (id == PlayerActionId.quality || id == PlayerActionId.line)) {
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

/// 一条候选在「这个宿主此刻」的判定：清单条目 + `_tierFor` 现算出的档 + 落哪一簇。
///
/// 私有、且只活在 resolver 内部——`PlayerAction` 不带 tier 正是为了不给下游
/// （Task 5/6/8/9/10）留一个能读到「过时 tier」的入口。
typedef _Resolved = ({PlayerAction action, PlayerActionTier tier, bool onTop});

/// [isTouch] 默认 false —— 桌面所有调用点都不传，产出的清单必须与触屏适配之前逐字相同
/// （回归钉在 `test/player_action_set_test.dart`）。它只影响一件事：触屏格子的
/// [PlayerActionId.muteTile] 是否在场。
///
/// [customLayout] 非空＝**用户自定义布局**：按槽位里的 id 顺序原样落位，不再走
/// `_tierFor` 的平铺/收纳判定（那是默认布局的宽度策略，用户已明确指定了位置）。
/// 不在任何槽位里的动作、以及宽度仍装不下的尾件，统一进 overflow；overflow 只有
/// 在用户保留了 `more` 时才有入口（`showMore`），把 `⋮` 一起移除后这些动作就只剩
/// 数据、不再可达——编辑器会在移除关键项前确认。传 null＝完全按默认 resolver。
PlayerActionLayout resolvePlayerActions({
  required PlayerHost host,
  required double availableWidth,
  bool isVertical = false,
  bool canCloseTile = false,
  bool hasQuality = true,
  bool hasLine = true,
  bool isTouch = false,

  /// 这一端有没有可用的系统小窗（iOS 的 `enablePIP` 是空实现）。
  bool canSmallWindow = true,

  /// 宿主本身有顶栏、但这一层不打算画它时传 false（移动端竖屏条带）：
  /// 带 `placeInTopBar` 的件与 `⋮` 一起留在底栏，不会再被分到一块不存在的顶栏里。
  bool showTopCluster = true,
  Map<PlayerLayoutSlot, List<PlayerActionId>>? customLayout,
}) {
  final topHost = showTopCluster && hasTopCluster(host);
  final available = <PlayerAction>[
    for (final action in _kAllActions)
      if (isPlayerActionAvailable(
        action.id,
        host,
        canCloseTile: canCloseTile,
        hasQuality: hasQuality,
        hasLine: hasLine,
        isTouch: isTouch,
        canSmallWindow: canSmallWindow,
      ))
        action,
  ];
  if (customLayout != null) {
    return _resolveCustomLayout(
      host: host,
      topHost: topHost,
      availableWidth: availableWidth,
      available: available,
      customLayout: customLayout,
    );
  }
  final candidates = <_Resolved>[
    for (final action in available)
      (
        action: action,
        tier: _tierFor(action.id, host, isVertical: isVertical),
        // 没有顶栏的宿主（小窗、格子）把带 `placeInTopBar` 的件留在底栏：
        // 否则它既不在顶簇也不在底簇，成了谁也渲染不到的孤儿。
        onTop: topHost && action.placeInTopBar,
      ),
  ];

  // **分簇预算**：右上那一簇与底栏各自量一次宽。共用一个总预算的话，「挪去顶栏那几件」
  // 仍记在底栏头上，底栏会误判装不下、白白把件收进 ⋮。
  // `⋮` 归顶簇持有（见 [hasTopCluster]），所以只有顶簇给它留位；底簇装不下的件沉进
  // 的是同一份 overflow，也就是顶栏那颗 `⋮` 的抽屉。
  double budgetFor({required bool onTop}) {
    final inCluster = candidates.where((e) => e.onTop == onTop);
    final nonMenuTotal = inCluster
        .where((e) => e.tier != PlayerActionTier.menuOnly)
        .fold<double>(0, (sum, e) => sum + e.action.slotWidth);
    final hostsMenu = onTop == topHost;
    // 「有没有东西可收」问的是整份清单：menuOnly 那几件（画面尺寸／分享…）没有
    // placeInTopBar，按声明落在底簇，可 `⋮` 是**顶簇**的那颗——所以判据不能只看本簇，
    // 否则顶簇不留位、底簇白留 40，那颗 ⋮ 挤到顶簇最后一颗按钮的位置上。
    final hasAnyMenuContent = candidates.any(
      (e) => e.tier == PlayerActionTier.menuOnly,
    );
    final needsMenu = (hostsMenu && hasAnyMenuContent) || nonMenuTotal > availableWidth;
    return availableWidth - (needsMenu ? kOverflowButtonWidth : 0);
  }

  final topBar = <PlayerAction>[];
  final bar = <PlayerAction>[];
  final overflow = <PlayerAction>[];
  var topBudget = budgetFor(onTop: true);
  var barBudget = budgetFor(onTop: false);
  for (final candidate in candidates) {
    final action = candidate.action;
    if (candidate.tier == PlayerActionTier.menuOnly) {
      overflow.add(action);
      continue;
    }
    final budget = candidate.onTop ? topBudget : barBudget;
    // core 无条件在场：宽度不够也要留住，这是「常驻至少三件」的底线。
    if (candidate.tier == PlayerActionTier.core || budget >= action.slotWidth) {
      if (candidate.onTop) {
        topBar.add(action);
        topBudget -= action.slotWidth;
      } else {
        bar.add(action);
        barBudget -= action.slotWidth;
      }
      continue;
    }
    overflow.add(action);
  }
  return PlayerActionLayout(
    // 标题/返回不是「动作」：不在 candidates 里，也不占宽度预算；只按宿主默认值
    // 决定左上角有什么（全屏 [返回, 标题]，窗口化默认空）。
    topLeft: !topHost
        ? const []
        : [
            if (host == PlayerHost.fullscreen) kPlayerBackAction,
            if (playerTitleDefaultFor(host)) kPlayerTitleAction,
          ],
    topBar: topBar,
    bar: bar,
    // candidates 本身就是 `_kAllActions` 的声明顺序（上面只是往里跳不存在项），
    // 所以「全集」直接取它，不用再从三个分簇清单现拼一份顺序出来。
    all: [for (final c in candidates) c.action],
    overflow: overflow,
  );
}

/// 用户自定义布局的 resolver：槽位顺序即显示顺序。
///
/// 置顶/靠右不再读清单里的静态旗标，而是由**当前槽位**重新生成一条 `PlayerAction`
/// 副本：这样同一个动作可以随用户拖动在左右簇之间搬家，renderer 的分组仍只认
/// `rightSide`/`placeInTopBar` 两个字段，不需要为「自定义」再开一条渲染路径。
PlayerActionLayout _resolveCustomLayout({
  required PlayerHost host,
  required bool topHost,
  required double availableWidth,
  required List<PlayerAction> available,
  required Map<PlayerLayoutSlot, List<PlayerActionId>> customLayout,
}) {
  final byId = {for (final action in available) action.id: action};

  // 左上角的返回/标题是结构项：只认 topLeft，按用户排的顺序出现；没有顶栏时丢弃。
  final topLeftIds = customLayout[PlayerLayoutSlot.topLeft] ?? const <PlayerActionId>[];
  final topLeft = <PlayerAction>[];
  if (topHost) {
    for (final id in topLeftIds) {
      if (id == PlayerActionId.title) {
        if (!topLeft.any((a) => a.id == PlayerActionId.title)) {
          topLeft.add(kPlayerTitleAction);
        }
      } else if (id == PlayerActionId.back) {
        if (host == PlayerHost.fullscreen && !topLeft.any((a) => a.id == PlayerActionId.back)) {
          topLeft.add(kPlayerBackAction);
        }
      }
    }
  }

  // 「更多」是结构项：有顶栏的宿主认 topRight，没有的认 barRight；它不在
  // `available` 里，不能占宽度，也不能被当作普通动作画两次。
  final moreSlot = hasTopCluster(host) ? PlayerLayoutSlot.topRight : PlayerLayoutSlot.barRight;
  final showMore = (customLayout[moreSlot] ?? const <PlayerActionId>[]).contains(PlayerActionId.more);

  PlayerAction placeAt(PlayerAction action, PlayerLayoutSlot slot) => PlayerAction(
        id: action.id,
        title: action.title,
        slotWidth: action.slotWidth,
        placeInTopBar: topHost && slot == PlayerLayoutSlot.topRight,
        rightSide: slot == PlayerLayoutSlot.barRight,
      );

  final seen = <PlayerActionId>{};
  List<PlayerAction> take(PlayerLayoutSlot slot) {
    final result = <PlayerAction>[];
    for (final id in customLayout[slot] ?? const <PlayerActionId>[]) {
      if (id == PlayerActionId.title || id == PlayerActionId.back || id == PlayerActionId.more) {
        continue;
      }
      final action = byId[id];
      // 运行时不可用的动作（这个平台没有清晰度、这一格不能关）直接跳过，
      // 与默认 resolver 同一口径；重复配置只认第一处。
      if (action == null || !seen.add(id)) {
        continue;
      }
      result.add(placeAt(action, slot));
    }
    return result;
  }

  final topBar = topHost ? take(PlayerLayoutSlot.topRight) : <PlayerAction>[];
  final bar = <PlayerAction>[
    ...take(PlayerLayoutSlot.barLeft),
    // 没有顶栏的宿主把右上角那一簇并到右下（并改标 rightSide）：否则这些件
    // 要么没有落点，要么被 renderer 按「左簇」排到条带最左边。
    if (!topHost)
      ...take(PlayerLayoutSlot.topRight).map(
        (a) => PlayerAction(
          id: a.id,
          title: a.title,
          slotWidth: a.slotWidth,
          rightSide: true,
        ),
      ),
    ...take(PlayerLayoutSlot.barRight),
  ];
  final hidden = <PlayerAction>[
    for (final action in available)
      if (!seen.contains(action.id)) action,
  ];
  final overflow = <PlayerAction>[...hidden];
  // `⋮` 归顶簇持有；没有顶栏的宿主由底栏自己画，得在底栏预算里给它留位。
  final menuOnBar = !topHost;
  // 窗口化宿主的 `⋮` 恒列全集（`PlayerActionBar.menuItems = layout.all`，桌面顶簇与
  // 手机竖屏底栏都是），只要 showMore 为真就一定会画出来——预算必须按它在场算，
  // 不能只看 hidden 是否为空：自定义布局把全部动作都摆进槽位时 hidden 为空，
  // 少留 40px 就会顶出 RenderFlex 溢出。其他宿主仍只列 overflow。
  final menuAlwaysVisible = showMore && host == PlayerHost.windowed;
  var hasMenu = showMore && (menuAlwaysVisible || hidden.isNotEmpty);

  // 宽度兜底：自定义位置不被 `_tierFor` 的档位保护，窄窗口里仍可能装不下。
  // 从右往左沉进 `⋮`（左侧通常是用户最先看的那几件），保证不出现 RenderFlex 溢出。
  var barBudget = availableWidth - (menuOnBar && hasMenu ? kOverflowButtonWidth : 0);
  var barTotal = bar.fold<double>(0, (sum, a) => sum + a.slotWidth);
  while (barTotal > barBudget && bar.isNotEmpty) {
    final removed = bar.removeLast();
    overflow.insert(0, removed);
    barTotal -= removed.slotWidth;
    if (!hasMenu && showMore) {
      hasMenu = true;
      if (menuOnBar) {
        barBudget -= kOverflowButtonWidth;
      }
    }
  }

  if (topHost) {
    var topBudget = availableWidth - (hasMenu ? kOverflowButtonWidth : 0);
    var topTotal = topBar.fold<double>(0, (sum, a) => sum + a.slotWidth);
    while (topTotal > topBudget && topBar.isNotEmpty) {
      final removed = topBar.removeLast();
      overflow.insert(0, removed);
      topTotal -= removed.slotWidth;
      if (!hasMenu && showMore) {
        hasMenu = true;
        topBudget -= kOverflowButtonWidth;
      }
    }
  }

  // `⋮` 的展示顺序跟默认 resolver 一样回到声明顺序：宽度沉底的件是先收进来的，
  // 不排序会让同一个动作在「装得下」和「装不下」两种窗口宽度下换位置。
  final declarationOrder = {
    for (var i = 0; i < _kAllActions.length; i++) _kAllActions[i].id: i,
  };
  overflow.sort(
    (a, b) => declarationOrder[a.id]!.compareTo(declarationOrder[b.id]!),
  );

  return PlayerActionLayout(
    topLeft: topLeft,
    topBar: topBar,
    bar: bar,
    showMore: showMore,
    // 全集仍是声明顺序：窗口化宿主的 `⋮` 把它当直达入口，被用户从条带移除的动作
    // 也还留在这里，免得「移掉就再也找不回来」。
    all: available,
    overflow: overflow,
  );
}
