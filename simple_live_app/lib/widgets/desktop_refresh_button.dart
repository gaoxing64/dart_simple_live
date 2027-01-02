import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/prism/app_glyphs.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/widgets/prism_glass_motion.dart';

class DesktopRefreshButton extends StatelessWidget {
  final bool refreshing;
  final Function()? onPressed;
  const DesktopRefreshButton({
    required this.refreshing,
    this.onPressed,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final glass = LiquidGlassScope.of(context);
    final enabled = !refreshing && onPressed != null;
    final icon = PrismGlassSwapIcon(
      child: refreshing
          ? const ActivityIndicator(key: ValueKey('refreshing'), size: 20)
          : GlyphIcon(
              AppGlyphs.refresh,
              key: const ValueKey('refresh'),
              size: 22,
              color: enabled ? scheme.onSurface : scheme.onSurface.withValues(alpha: 0.38),
            ),
    );
    final inner = ElasticPress(
      enabled: enabled,
      child: ElasticHover(
        child: Tooltip(
          message: refreshing ? '刷新中' : '刷新',
          child: PressSurface(
            fill: AppPalette.transparent,
            shape: AppShape.full,
            look: PressLook.none,
            onPressed: enabled ? () => onPressed!() : null,
            child: SizedBox.square(
              dimension: 44,
              child: Center(child: icon),
            ),
          ),
        ),
      ),
    );
    if (glass) {
      return LiquidGlass(
        style: LiquidGlassStyle.regular(scheme),
        shadows: menuShadows(scheme),
        child: inner,
      );
    }
    return Surface(
      color: SurfaceLevel.floatingOf(scheme).colorOf(scheme),
      shape: AppShape.circle.copyWith(
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4)),
      ),
      elevation: 2,
      shadowColor: scheme.shadow.withValues(alpha: 0.18),
      clipBehavior: Clip.antiAlias,
      child: inner,
    );
  }
}
