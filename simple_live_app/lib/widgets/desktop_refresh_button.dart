import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/prism/app_glyphs.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';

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
    final inner = SizedBox.square(
      dimension: 44,
      child: refreshing
          ? const Center(child: ActivityIndicator(size: 20))
          : IconButton(
              tooltip: '刷新',
              onPressed: onPressed == null ? null : () => onPressed!(),
              icon: const GlyphIcon(AppGlyphs.refresh, size: 22),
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
