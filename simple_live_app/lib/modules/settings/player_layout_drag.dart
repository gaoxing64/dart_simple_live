import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_views.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';

/// 触屏长按以避免拦截素材列表滚动，鼠标按下直接拖动。
Widget playerLayoutDraggable({
  required PlayerActionId id,
  required Widget child,
  required VoidCallback onStart,
  required VoidCallback onEnd,
}) {
  final feedback = Material(
    color: Colors.transparent,
    child: Chip(avatar: Icon(playerActionIcon(id), size: 18), label: Text(playerActionTitle(id))),
  );
  if (AppSettingsController.isDesktop) {
    return Draggable<PlayerActionId>(
      data: id,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: feedback,
      onDragStarted: onStart,
      onDragEnd: (_) => onEnd(),
      childWhenDragging: Opacity(opacity: 0.3, child: child),
      child: child,
    );
  }
  return LongPressDraggable<PlayerActionId>(
    data: id,
    dragAnchorStrategy: pointerDragAnchorStrategy,
    feedback: feedback,
    onDragStarted: onStart,
    onDragEnd: (_) => onEnd(),
    childWhenDragging: Opacity(opacity: 0.3, child: child),
    child: child,
  );
}
