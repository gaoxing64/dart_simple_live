import 'player_actions.dart';
import 'player_layout.dart';

/// 每次操作生成新状态，已保存的配置和撤销历史不会被拖拽操作原地修改。
class PlayerLayoutEditorSession {
  PlayerLayoutEditorSession(
    this.initial,
    this.host, {
    required this.touch,
    required this.canSmallWindow,
    this.hiddenActions = const {},
  }) : draft = initial;

  final PlayerLayoutState initial;
  final bool touch;
  final bool canSmallWindow;
  PlayerLayoutState draft;
  PlayerHost host;
  final Set<PlayerActionId> hiddenActions;
  final _history = <(PlayerHost, PlayerLayoutState)>[];

  bool get canUndo => _history.isNotEmpty;
  bool get dirty => encodePlayerLayoutState(initial) != encodePlayerLayoutState(draft);
  bool get scoped => draft.isScoped(host);
  PlayerLayoutOverride get layout => effectivePlayerLayout(host, draft, isTouch: touch, canSmallWindow: canSmallWindow);
  List<PlayerActionId> get available => playerLayoutAvailableFor(host, isTouch: touch, canSmallWindow: canSmallWindow)
      .where((id) => !hiddenActions.contains(id))
      .toList();

  void _update(PlayerLayoutState next) {
    if (encodePlayerLayoutState(next) == encodePlayerLayoutState(draft)) return;
    _history.add((host, draft));
    if (_history.length > 50) _history.removeAt(0);
    draft = next;
  }

  void undo() {
    if (!canUndo) return;
    final previous = _history.removeLast();
    host = previous.$1;
    draft = previous.$2;
  }

  void toggleScope() {
    final scenes = {...draft.exceptions};
    if (scoped) {
      scenes.remove(host);
    } else {
      scenes[host] = layout;
    }
    _update(PlayerLayoutState(base: draft.base, exceptions: scenes));
  }

  void reset({bool all = false}) {
    if (all) {
      _update(const PlayerLayoutState());
    } else if (scoped) {
      _write(playerLayoutDefaultFor(host, isTouch: touch, canSmallWindow: canSmallWindow));
    } else {
      _update(PlayerLayoutState(exceptions: draft.exceptions));
    }
  }

  void _write(PlayerLayoutOverride value) {
    if (scoped) {
      _update(PlayerLayoutState(base: draft.base, exceptions: {...draft.exceptions, host: value}));
    } else {
      _update(PlayerLayoutState(
          base: foldLayoutIntoBase(host, value, draft.base ?? layout, isTouch: touch, canSmallWindow: canSmallWindow),
          exceptions: draft.exceptions));
    }
  }

  PlayerLayoutSlot? slotOf(PlayerActionId id) {
    for (final entry in layout.entries) {
      if (entry.value.contains(id)) return entry.key;
    }
    return null;
  }

  void remove(PlayerActionId id) {
    final next = layout;
    for (final ids in next.values) {
      ids.remove(id);
    }
    _write(next);
  }

  /// index 是移除原件后的目标序号。
  void place(PlayerActionId id, PlayerLayoutSlot slot, {int? index}) {
    if (!available.contains(id) || !playerLayoutCanPlace(host, slot, id)) return;
    final currentSlot = slotOf(id);
    if (currentSlot == slot && index != null) {
      final current = layout[slot]!;
      final currentIndex = current.indexOf(id);
      if (index == currentIndex || index == currentIndex + 1) return;
    }
    final next = layout;
    for (final ids in next.values) {
      ids.remove(id);
    }
    final ids = next[slot]!;
    final end = ids.contains(PlayerActionId.more) ? ids.indexOf(PlayerActionId.more) : ids.length;
    ids.insert(id == PlayerActionId.more ? ids.length : (index ?? end).clamp(0, end), id);
    _write(next);
  }
}
