import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/widgets/m3e_loading_indicator.dart';

class DesktopRefreshButton extends StatelessWidget {
  final bool refreshing;
  final Function()? onPressed;
  const DesktopRefreshButton({required this.refreshing, this.onPressed, super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      shape: CircleBorder(
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4)),
      ),
      elevation: 2,
      shadowColor: scheme.shadow.withValues(alpha: 0.18),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 44,
        height: 44,
        child: refreshing
            ? const Center(
                child: M3ELoadingIndicator(size: 22),
              )
            : IconButton(
                style: AppStyle.iconButtonStyle(scheme),
                tooltip: "刷新",
                onPressed: onPressed,
                icon: const Icon(Icons.refresh_rounded),
              ),
      ),
    );
  }
}
