import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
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
  final feedback = DefaultTextStyle.merge(
    style: const TextStyle(decoration: TextDecoration.none),
    child: Builder(
      builder: (context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: context.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(AppCorner.full),
          border: Border.all(
            color: context.colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(playerActionIcon(id), size: 16, color: context.colorScheme.onSurface),
            const SizedBox(width: 6),
            Text(
              playerActionTitle(id),
              style: TextStyle(fontSize: 12, color: context.colorScheme.onSurface),
            ),
          ],
        ),
      ),
    ),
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
