/// 播放器控制项布局的**纯数据层**：一份通用布局、少量场景例外、投影规则与 JSON 编解码。
///
/// 模型只有一份配置：[PlayerLayoutState.base] 是四槽位全序的通用布局，四个宿主
/// 默认都把它投影到自己的拓扑上；只有用户显式「为此场景单独设置」过的宿主才在
/// [PlayerLayoutState.exceptions] 里存一份自己的布局。
///
/// 早先这里维护四份独立表，再用「跟随链 + 成环检测 + 跨形态归一」让它们互相复用——
/// 那整套机制本质上是在手工模拟「其实只想配一份」。现在跟随链整块删除，
/// [projectPlayerLayoutFor] 从「跟随专用」升格成**唯一的渲染路径**。
///
/// 不碰 controller / 渲染层 / 本地存储，设置页与 resolver 都能直接 import，
/// 规则本身可以在单测里扫边界（见 `test/player_layout_test.dart`）。
library;

import 'dart:convert';

import 'package:simple_live_app/modules/live_room/player/player_actions.dart';

typedef PlayerLayoutOverride = Map<PlayerLayoutSlot, List<PlayerActionId>>;

/// 用来编辑/存放通用布局的规范宿主：它有完整的四簇，其它宿主都是它的投影。
const PlayerHost kPlayerLayoutBaseHost = PlayerHost.windowed;

/// 一份完整的布局配置。
class PlayerLayoutState {
  const PlayerLayoutState({
    this.base,
    this.exceptions = const {},
  });

  /// 通用布局（[kPlayerLayoutBaseHost] 的四槽位全序）；为 null 时各宿主使用默认布局。
  final PlayerLayoutOverride? base;

  /// 显式单独设置过的宿主。键只在用户 fork 时出现，没出现＝共享通用布局。
  final Map<PlayerHost, PlayerLayoutOverride> exceptions;

  bool get isEmpty => base == null && exceptions.isEmpty;

  bool isScoped(PlayerHost host) => exceptions.containsKey(host);
}

/// 设置页里的宿主顺序：从最常用的窗口化开始，格子放最后。
const List<PlayerHost> kPlayerLayoutHostOrder = [
  PlayerHost.windowed,
  PlayerHost.fullscreen,
  PlayerHost.smallWindow,
  PlayerHost.tile,
];

String playerLayoutHostTitle(PlayerHost host) => switch (host) {
      PlayerHost.windowed => "窗口化",
      PlayerHost.fullscreen => "全屏播放",
      PlayerHost.smallWindow => "小窗播放",
      PlayerHost.tile => "多开格子",
    };

List<PlayerLayoutSlot> playerLayoutSlotsFor(PlayerHost host) => PlayerLayoutSlot.values;

String playerLayoutSlotTitle(PlayerLayoutSlot slot) => switch (slot) {
      PlayerLayoutSlot.topLeft => "左上角",
      PlayerLayoutSlot.topRight => "右上角",
      PlayerLayoutSlot.barLeft => "左下角",
      PlayerLayoutSlot.barRight => "右下角",
    };

/// 结构项/动作能不能落在某个槽位。
///
/// 这是编辑器、控制器与解码器共用的唯一落点规则：标题、返回只认左上角；
/// `⋮` 只认宿主自己的右簇；普通动作不能进左上角。
bool playerLayoutCanPlace(
  PlayerHost host,
  PlayerLayoutSlot slot,
  PlayerActionId id,
) {
  switch (id) {
    case PlayerActionId.title:
      return slot == PlayerLayoutSlot.topLeft && (host == PlayerHost.windowed || host == PlayerHost.fullscreen);
    case PlayerActionId.back:
      return slot == PlayerLayoutSlot.topLeft;
    case PlayerActionId.more:
      return slot == PlayerLayoutSlot.topRight;
    default:
      return slot != PlayerLayoutSlot.topLeft;
  }
}

/// 这个宿主能加入布局的动作全集。
///
/// 直接问 resolver 的可用性判定（传「全都有」的运行时条件），不另写一份名单：
/// 编辑器里能加、条带上却被 `_available` 过滤掉，会变成一条永远画不出来的配置。
List<PlayerActionId> playerLayoutAvailableFor(
  PlayerHost host, {
  bool isTouch = true,
  bool canSmallWindow = true,
}) =>
    [
      for (final id in PlayerActionId.values)
        if (isPlayerActionAvailable(
          id,
          host,
          hasQuality: true,
          hasLine: true,
          isTouch: isTouch,
          canSmallWindow: canSmallWindow,
        ))
          id,
    ];

/// 这个宿主的默认布局（用户没配过通用布局时编辑器里展示的那份）。
///
/// 用 resolver 在「无限宽、清晰度/线路都有」下算一遍再拆槽位：默认值不是另一份
/// 手抄的名单，将来条带默认怎么排，这里就跟着怎么排。
Map<PlayerLayoutSlot, List<PlayerActionId>> playerLayoutDefaultFor(
  PlayerHost host, {
  bool isTouch = true,
  bool canSmallWindow = true,
}) {
  final layout = resolvePlayerActions(
    host: host,
    availableWidth: double.infinity,
    canSmallWindow: canSmallWindow,
    isTouch: isTouch,
  );
  final topRight = [for (final a in layout.topBar) a.id];
  final barRight = [
    for (final a in layout.bar)
      if (a.rightSide) a.id,
  ];
  topRight.add(PlayerActionId.more);
  return {
    PlayerLayoutSlot.topLeft: [for (final a in layout.topLeft) a.id],
    PlayerLayoutSlot.topRight: topRight,
    PlayerLayoutSlot.barLeft: [
      for (final a in layout.bar)
        if (!a.rightSide) a.id,
    ],
    PlayerLayoutSlot.barRight: barRight,
  };
}

/// 仅过滤当前宿主不可用的项，四个区域保留相同的顺序。
PlayerLayoutOverride projectPlayerLayoutFor(
  PlayerHost host,
  PlayerLayoutOverride layout, {
  bool isTouch = true,
  bool canSmallWindow = true,
}) {
  final available = playerLayoutAvailableFor(
    host,
    isTouch: isTouch,
    canSmallWindow: canSmallWindow,
  ).toSet();
  final normalized = <PlayerLayoutSlot, List<PlayerActionId>>{
    for (final slot in playerLayoutSlotsFor(host)) slot: <PlayerActionId>[],
  };
  final seen = <PlayerActionId>{};

  void place(PlayerLayoutSlot slot, PlayerActionId id) {
    if (!available.contains(id) || !playerLayoutCanPlace(host, slot, id)) {
      return;
    }
    if (!seen.add(id)) {
      return;
    }
    normalized[slot]!.add(id);
  }

  for (final slot in const [
    PlayerLayoutSlot.topLeft,
    PlayerLayoutSlot.topRight,
    PlayerLayoutSlot.barLeft,
    PlayerLayoutSlot.barRight,
  ]) {
    for (final id in layout[slot] ?? const <PlayerActionId>[]) {
      place(id == PlayerActionId.more ? PlayerLayoutSlot.topRight : slot, id);
    }
  }
  return normalized;
}

/// [state] 下 [host] 此刻生效的布局。
///
/// 优先级：场景例外 > 通用布局 > 这个宿主自己的默认布局。最后一步永远走
/// [projectPlayerLayoutFor]，设置页展示与渲染层拿到的是同一份。
PlayerLayoutOverride effectivePlayerLayout(
  PlayerHost host,
  PlayerLayoutState state, {
  bool isTouch = true,
  bool canSmallWindow = true,
}) {
  final raw = state.exceptions[host] ??
      state.base ??
      playerLayoutDefaultFor(
        host,
        isTouch: isTouch,
        canSmallWindow: canSmallWindow,
      );
  return projectPlayerLayoutFor(
    host,
    raw,
    isTouch: isTouch,
    canSmallWindow: canSmallWindow,
  );
}

/// 将不可见的宿主专用动作留在原位置，防止跨场景编辑时丢失。
PlayerLayoutOverride foldLayoutIntoBase(
  PlayerHost host,
  PlayerLayoutOverride edited,
  PlayerLayoutOverride base, {
  bool isTouch = true,
  bool canSmallWindow = true,
}) {
  final available = playerLayoutAvailableFor(host, isTouch: isTouch, canSmallWindow: canSmallWindow).toSet();
  final next = <PlayerLayoutSlot, List<PlayerActionId>>{};
  for (final slot in PlayerLayoutSlot.values) {
    final ids = List<PlayerActionId>.of(edited[slot] ?? const []);
    final previous = base[slot] ?? const [];
    for (var i = 0; i < previous.length; i++) {
      final id = previous[i];
      if (!available.contains(id) && !ids.contains(id)) ids.insert(i.clamp(0, ids.length), id);
    }
    next[slot] = ids;
  }
  return next;
}

String encodePlayerLayout(Map<PlayerHost, PlayerLayoutOverride> overrides) {
  if (overrides.isEmpty) {
    return '';
  }
  return jsonEncode(_layoutsToJson(overrides));
}

/// 完整配置（通用布局 + 场景例外）→ 存盘 JSON。
String encodePlayerLayoutState(PlayerLayoutState state) {
  if (state.isEmpty) {
    return '';
  }
  return jsonEncode({
    'version': 3,
    if (state.base != null) 'base': _slotsToJson(state.base!),
    if (state.exceptions.isNotEmpty) 'exceptions': _layoutsToJson(state.exceptions),
  });
}

/// JSON → 覆盖表（按宿主的布局表）。坏数据一律跳过。
Map<PlayerHost, PlayerLayoutOverride> decodePlayerLayout(String raw) {
  if (raw.isEmpty) {
    return {};
  }
  try {
    final parsed = jsonDecode(raw);
    if (parsed is! Map) {
      return {};
    }
    return _layoutsFromJson(parsed.cast<String, dynamic>());
  } catch (_) {
    return {};
  }
}

/// JSON → 完整配置。
///
/// 兼容两种旧格式：顶层直接是宿主布局表，以及 `{layouts, follows}`。两者都在
/// [decodePlayerLayoutState] 里折叠成「通用布局 + 尽量少的例外」，用户升级后
/// 看到的效果与升级前一致；跟随关系不再是一份需要长期维护的状态。
PlayerLayoutState decodePlayerLayoutState(String raw) {
  if (raw.isEmpty) {
    return const PlayerLayoutState();
  }
  try {
    final parsed = jsonDecode(raw);
    if (parsed is! Map) {
      return const PlayerLayoutState();
    }
    final decoded = parsed.cast<String, dynamic>();
    final version = decoded['version'];
    if (version != 2 && version != 3) _upgradeFourSlots(decoded);
    if (version != 3) _mergeLegacyActions(decoded);
    if (decoded.containsKey('base') || decoded.containsKey('exceptions')) {
      final baseRaw = decoded['base'];
      // 通用布局允许标题，投影到实际宿主时再过滤专用动作。
      final base = baseRaw is Map ? _slotsFromJson(baseRaw.cast<String, dynamic>(), PlayerHost.fullscreen) : null;
      final exceptionsRaw = decoded['exceptions'];
      final exceptions = exceptionsRaw is Map
          ? _layoutsFromJson(exceptionsRaw.cast<String, dynamic>())
          : <PlayerHost, PlayerLayoutOverride>{};
      return PlayerLayoutState(base: base, exceptions: exceptions);
    }
    return _migrateLegacy(decoded);
  } catch (_) {
    return const PlayerLayoutState();
  }
}

/// 旧配置迁移：把「四份独立表 + 跟随链」折叠成一份通用布局与差异例外。
///
/// 做法是先按旧的跟随链算出每个宿主当时**实际生效**的布局，再把窗口化那份当
/// 通用布局；其余宿主若与「通用布局投影过来」不同，就为它留一份例外。这样既
/// 不丢用户排过的顺序，也不需要把成环检测、多级解析留在新代码里。
PlayerLayoutState _migrateLegacy(Map<String, dynamic> decoded) {
  final layoutsRaw = decoded.containsKey('layouts') ? decoded['layouts'] : decoded;
  final layouts =
      layoutsRaw is Map ? _layoutsFromJson(layoutsRaw.cast<String, dynamic>()) : <PlayerHost, PlayerLayoutOverride>{};

  final follows = <PlayerHost, PlayerHost>{};
  final followsRaw = decoded['follows'];
  if (followsRaw is Map) {
    final hosts = {for (final h in PlayerHost.values) h.name: h};
    for (final entry in followsRaw.entries) {
      final host = entry.key is String ? hosts[entry.key] : null;
      final target = entry.value is String ? hosts[entry.value] : null;
      if (host == null || target == null || host == target) {
        continue;
      }
      follows[host] = target;
    }
  }
  if (layouts.isEmpty && follows.isEmpty) {
    return const PlayerLayoutState();
  }

  PlayerHost sourceOf(PlayerHost host) {
    var current = host;
    final visited = <PlayerHost>{host};
    while (true) {
      final next = follows[current];
      if (next == null || next == current || !visited.add(next)) {
        return current;
      }
      current = next;
    }
  }

  PlayerLayoutOverride effectiveFor(PlayerHost host) {
    final source = sourceOf(host);
    final raw = layouts[source] ?? playerLayoutDefaultFor(source);
    return projectPlayerLayoutFor(host, raw);
  }

  final candidateBase = effectiveFor(kPlayerLayoutBaseHost);
  // 窗口化自己没被配过、也没跟随别人时，别把「当前版本的默认布局」写成用户
  // 配置：留 null 让它继续跟随默认 resolver，将来默认调整时自动跟上。
  final hadOwnBase = layouts.containsKey(kPlayerLayoutBaseHost) || follows.containsKey(kPlayerLayoutBaseHost);
  final base = hadOwnBase ? candidateBase : null;

  final state = PlayerLayoutState(base: base);
  final exceptions = <PlayerHost, PlayerLayoutOverride>{};
  for (final host in kPlayerLayoutHostOrder) {
    final effective = effectiveFor(host);
    final baseline = effectivePlayerLayout(host, state);
    if (!_sameLayout(effective, baseline)) {
      exceptions[host] = effective;
    }
  }
  return PlayerLayoutState(base: base, exceptions: exceptions);
}

bool _sameLayout(PlayerLayoutOverride a, PlayerLayoutOverride b) {
  for (final slot in PlayerLayoutSlot.values) {
    final left = a[slot] ?? const <PlayerActionId>[];
    final right = b[slot] ?? const <PlayerActionId>[];
    if (left.length != right.length) {
      return false;
    }
    for (var i = 0; i < left.length; i++) {
      if (left[i] != right[i]) {
        return false;
      }
    }
  }
  return true;
}

Map<String, Object?> _layoutsToJson(
  Map<PlayerHost, PlayerLayoutOverride> overrides,
) =>
    {
      for (final entry in overrides.entries) entry.key.name: _slotsToJson(entry.value),
    };

Map<String, Object?> _slotsToJson(PlayerLayoutOverride slots) => {
      for (final slot in slots.entries) slot.key.name: [for (final id in slot.value) id.name],
    };

Map<PlayerHost, PlayerLayoutOverride> _layoutsFromJson(
  Map<String, dynamic> decoded,
) {
  final hosts = {for (final h in PlayerHost.values) h.name: h};
  final result = <PlayerHost, PlayerLayoutOverride>{};
  for (final hostEntry in decoded.entries) {
    final host = hosts[hostEntry.key];
    final rawOverride = hostEntry.value;
    if (host == null || rawOverride is! Map) {
      continue;
    }
    final effective = _slotsFromJson(rawOverride.cast<String, dynamic>(), host);
    // 槽位名全部未知（枚举改名/手改 JSON）时为空。这种条目不能存成 `{}` 交出去：
    // 非空覆盖＝用户接管了排布，resolver 会把它当成「用户把控制项全删了」。
    if (effective == null || effective.isEmpty) {
      continue;
    }
    result[host] = effective;
  }
  return result;
}

/// 单份槽位表 → 布局。结构项错位、重复项、未知名字一律跳过；返回 null 表示
/// 整份都是坏数据（连一个合法槽位都没有）。
PlayerLayoutOverride? _slotsFromJson(
  Map<String, dynamic> decoded,
  PlayerHost host,
) {
  final slots = {for (final s in PlayerLayoutSlot.values) s.name: s};
  final actions = {for (final a in PlayerActionId.values) a.name: a};
  final effective = <PlayerLayoutSlot, List<PlayerActionId>>{};
  final seen = <PlayerActionId>{};
  for (final slotEntry in decoded.entries) {
    final slot = slots[slotEntry.key];
    final rawIds = slotEntry.value;
    if (slot == null || rawIds is! List) {
      continue;
    }
    final ids = <PlayerActionId>[];
    for (final rawId in rawIds) {
      final action = rawId is String ? actions[rawId] : null;
      if (action == null) {
        continue;
      }
      if (!playerLayoutCanPlace(host, slot, action)) {
        continue;
      }
      if (!seen.add(action)) {
        continue;
      }
      ids.add(action);
    }
    if (ids.remove(PlayerActionId.more)) ids.add(PlayerActionId.more);
    effective[slot] = ids;
  }
  return effective.isEmpty ? null : effective;
}

void _upgradeFourSlots(Map<String, dynamic> decoded) {
  void convert(dynamic raw, PlayerHost? host) {
    if (raw is! Map || !PlayerLayoutSlot.values.any((s) => raw[s.name] is List)) return;
    final ids = <String>{};
    for (final slot in PlayerLayoutSlot.values) {
      final values = raw[slot.name];
      if (values is! List) continue;
      ids.addAll(values.whereType<String>());
      values.removeWhere((id) => id == 'closeTile' || id == 'more');
    }
    List list(String key) => raw[key] is List ? raw[key] as List : (raw[key] = []);
    if (ids.contains('more')) list('topRight').add('more');
    // 旧版全屏可以主动移除返回，独立多开配置可以移除关闭。
    final hadBack = host == PlayerHost.tile ? ids.contains('closeTile') : host != PlayerHost.fullscreen;
    if (hadBack && !ids.contains('back')) list('topLeft').insert(0, 'back');
  }

  convert(decoded['base'], null);
  final scenes = decoded['exceptions'] ?? decoded['layouts'] ?? decoded;
  if (scenes is Map) {
    for (final host in PlayerHost.values) {
      convert(scenes[host.name], host);
    }
  }
}

/// v1/v2 → v3：把独立的弹幕开关、线路按钮折叠到对应设置入口。
///
/// 两套旧按钮同时存在时保留设置入口原有位置；只存在旧按钮时原地替换。
/// 遍历整个配置树而不是假设固定层级，因此早期独立宿主表与 `layouts/follows`
/// 也会一起升级。
void _mergeLegacyActions(Map<String, dynamic> decoded) {
  bool isLayoutMap(dynamic value) =>
      value is Map && PlayerLayoutSlot.values.any((slot) => value.containsKey(slot.name));

  void convertLayout(Map<dynamic, dynamic> layout) {
    final hasSettings = PlayerLayoutSlot.values.any(
      (slot) => layout[slot.name] is List && (layout[slot.name] as List).contains('danmakuSettings'),
    );
    final hasQuality = PlayerLayoutSlot.values.any(
      (slot) => layout[slot.name] is List && (layout[slot.name] as List).contains('quality'),
    );
    for (final slot in PlayerLayoutSlot.values) {
      final raw = layout[slot.name];
      if (raw is! List) continue;
      final converted = <dynamic>[];
      final seen = <String>{};
      for (final rawId in raw) {
        if (rawId is! String) {
          converted.add(rawId);
          continue;
        }
        String? mapped = rawId;
        if (rawId == 'danmakuToggle') {
          mapped = hasSettings ? null : 'danmakuSettings';
        } else if (rawId == 'line') {
          mapped = hasQuality ? null : 'quality';
        }
        if (mapped != null && seen.add(mapped)) {
          converted.add(mapped);
        }
      }
      layout[slot.name] = converted;
    }
  }

  void visit(dynamic node) {
    if (node is! Map) return;
    if (isLayoutMap(node)) {
      convertLayout(node);
      return;
    }
    for (final value in node.values) {
      visit(value);
    }
  }

  visit(decoded);
}
