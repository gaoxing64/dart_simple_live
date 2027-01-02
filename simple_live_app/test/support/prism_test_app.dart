import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/prism/app_prism_localizations.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';

/// Shared Prism test wrapper replacing `MaterialApp` / `GetMaterialApp`.
Widget wrapPrismTestApp(
  Widget child, {
  Brightness brightness = Brightness.light,
  LiquidGlassQuality? liquidGlass,
  Color seedColor = AppTheme.defaultSeedColor,
  ColorStyle style = ColorStyle.soft,
  bool wrapInOverlayHost = true,
  Size size = const Size(1280, 720),
  ScrollBehavior? scrollBehavior,
}) {
  final theme = AppTheme.buildThemeData(
    seedColor: seedColor,
    brightness: Brightness.light,
    style: style,
  );
  final darkTheme = AppTheme.buildThemeData(
    seedColor: seedColor,
    brightness: Brightness.dark,
    style: style,
  );

  return PrismApp(
    navigatorKey: AppRouter.navigatorKey,
    theme: theme,
    darkTheme: darkTheme,
    themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
    liquidGlass: liquidGlass,
    locale: const Locale('zh', 'CN'),
    localizationsDelegates: const [
      AppPrismLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    supportedLocales: const [Locale('zh', 'CN')],
    home: child,
    builder: (context, home) {
      final mediaSize = MediaQuery.maybeSizeOf(context) ?? size;
      Widget body = home ?? const SizedBox.shrink();
      if (wrapInOverlayHost) {
        body = AppOverlayHost(child: body);
      }
      return ViewScope(
        size: mediaSize,
        isMobile: mediaSize.width < 600,
        child: scrollBehavior != null ? ScrollConfiguration(behavior: scrollBehavior, child: body) : body,
      );
    },
  );
}
