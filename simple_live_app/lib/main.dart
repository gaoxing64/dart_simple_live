import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:get/get.dart';
import 'package:hive_ce_flutter/adapters.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:livecore/livecore.dart';
import 'package:logger/logger.dart';
import 'package:media_kit/media_kit.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_scroll_behavior.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/event_bus.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_prism_localizations.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/prism/system_accent_service.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/app/utils/listen_fourth_button.dart';
import 'package:simple_live_app/firebase_options.dart';
import 'package:simple_live_app/hive_registrar.g.dart';
import 'package:simple_live_app/modules/live_room/player/recording_ui.dart';
import 'package:simple_live_app/modules/other/debug_log_page.dart';
import 'package:simple_live_app/modules/settings/appstyle_settings/appstyle_setting_controller.dart';
import 'package:simple_live_app/services/changelog_service.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/firebase_service.dart' as app;
import 'package:simple_live_app/services/follow_block_service.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/history_service.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/services/migration_service.dart';
import 'package:simple_live_app/services/platform_service.dart';
import 'package:simple_live_app/services/playback/live_playback_audio_handler.dart';
import 'package:simple_live_app/services/playback/system_playback_hud.dart';
import 'package:simple_live_app/services/proxy/proxy_service.dart';
import 'package:simple_live_app/services/recording/recording_service.dart';
import 'package:simple_live_app/services/screen_awake_service.dart';
import 'package:simple_live_app/services/secure_vault_service.dart';
import 'package:simple_live_app/services/stream_relay/stream_relay_service.dart';
import 'package:simple_live_app/services/sync_service.dart';
import 'package:simple_live_app/services/translation/chat_translation_service.dart';
import 'package:simple_live_app/services/window_service.dart';
import 'package:simple_live_app/widgets/prism_window_title_bar.dart';
import 'package:window_manager/window_manager.dart';

void main(List<String> arguments) async {
  final launch = _LaunchArgs.parse(arguments);
  var path = (await getApplicationSupportDirectory()).path;
  var isPortable = false;
  if (!Platform.isAndroid && !Platform.isIOS) {
    final pathPortable = p.join(p.dirname(Platform.resolvedExecutable), 'data_hive_ce');
    final dirPortableExist = await Directory(pathPortable).exists();
    if (launch.help) {
      printHelp();
      return;
    }
    if (launch.portable || dirPortableExist) {
      path = pathPortable;
      isPortable = true;
    } else if (launch.unknown != null) {
      print('未知指令: ${launch.unknown}');
      printHelp();
      return;
    }
  }
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('zh_CN');
  if (kReleaseMode) {
    ErrorWidget.builder = (FlutterErrorDetails details) {
      Log.e(
        'ErrorWidget: ${details.exceptionAsString()}',
        details.stack ?? StackTrace.current,
      );
      return const _FriendlyErrorWidget();
    };
  }
  await RustLib.init();
  MediaKit.ensureInitialized();
  await Hive.initFlutter(
    (!Platform.isAndroid && !Platform.isIOS) ? path : null,
  );
  await initServices(storageDir: path, isPortable: isPortable);
  await SystemPlaybackHud.refresh();
  await initLivePlaybackAudioHandler();
  await initWindow();

  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: AppPalette.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: AppPalette.transparent,
    ),
  );
  runApp(const MyApp());
}

class _LaunchArgs {
  const _LaunchArgs({
    required this.portable,
    required this.help,
    required this.unknown,
  });

  final bool portable;
  final bool help;
  final String? unknown;

  static _LaunchArgs parse(List<String> arguments) {
    var portable = false;
    var help = false;
    String? unknown;

    for (final raw in arguments) {
      final arg = raw.toLowerCase();
      if (arg == '-p' || arg == '--portable') {
        portable = true;
      } else if (arg == '-h' || arg == '--help') {
        help = true;
      } else {
        unknown ??= raw;
      }
    }
    return _LaunchArgs(
      portable: portable,
      help: help,
      unknown: unknown,
    );
  }
}

class _GlobalShortcutListener extends StatefulWidget {
  const _GlobalShortcutListener({required this.child});

  final Widget child;

  @override
  State<_GlobalShortcutListener> createState() => _GlobalShortcutListenerState();
}

class _GlobalShortcutListenerState extends State<_GlobalShortcutListener> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'AppShortcuts');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final primary = FocusManager.instance.primaryFocus;
      if (primary == null || (primary is FocusScopeNode && primary.focusedChild == null)) {
        _focusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focusNode,
      onKeyEvent: _onKeyEvent,
      child: widget.child,
    );
  }

  static KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    final hk = HardwareKeyboard.instance;
    if (hk.isShiftPressed || hk.isControlPressed || hk.isAltPressed || hk.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    unawaited(_handleBackShortcut());
    return KeyEventResult.handled;
  }

  static Future<void> _handleBackShortcut() async {
    if (AppOverlay.hasActiveOverlay) {
      MyApp.appBack();
      return;
    }
    if (!Platform.isAndroid && !Platform.isIOS) {
      if (await windowManager.isFullScreen()) {
        await windowManager.setFullScreen(false);
        EventBus.instance.emit(EventBus.kEscapePressed, 0);
        return;
      }
    }
    Utils.appBack();
  }
}

void printHelp() {
  print('-p ：便携版启动');
  print('--portable：便携版启动');
  print('-h：帮助');
}

Future initWindow() async {
  if (!(Platform.isMacOS || Platform.isWindows || Platform.isLinux)) {
    return;
  }
  await windowManager.ensureInitialized();
  WindowService.instance.init();
}

Future initServices({
  required String storageDir,
  required bool isPortable,
}) async {
  Hive.registerAdapters();

  Utils.packageInfo = await PackageInfo.fromPlatform();
  Log.d('Init LocalStorage Service');
  await Get.put(LocalStorageService()).init();
  await Get.put(DBService()).init();
  await Get.put(SecureVaultService()).init(storageDir: storageDir, isPortable: isPortable);
  await Get.put(AppSettingsController()).onInit();
  await Get.put(ProxyService()).init();
  await Get.put(ChangelogService()).init();
  await Get.put(SystemAccentService()).init();
  await Get.put(AppStyleSettingController()).init();

  Get.put(FollowService());
  await MigrationService.migrateDataByVersion();
  Get.put(PlatformService());
  Get.put(SyncService());
  Get.put(HistoryService());
  Get.put(FollowBlockService());
  Get.put(StreamRelayService());
  Get.put(ScreenAwakeService());
  Get.put(ChatTranslationService());

  final recordingService = Get.put(
    RecordingService(
      onTaskCompleted: showRecordingCompletedNotice,
      onSpaceWarning: (msg) => AppOverlay.showToast(msg, level: BannerLevel.warning),
    ),
  );
  unawaited(recordingService.runStartupRecovery());

  if (!Platform.isAndroid && !Platform.isIOS) {
    Get.put(WindowService());
  }

  if (Platform.isAndroid) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    Get.put(app.FirebaseService());
  }

  initCoreLog();
}

void initCoreLog() {
  CoreLog.enableLog = !kReleaseMode || AppSettingsController.instance.logEnable.value;
  CoreLog.requestLogType = RequestLogType.short;
  CoreLog.onPrintLog = (level, msg) {
    switch (level) {
      case Level.debug:
        Log.d(msg);
        break;
      case Level.error:
        Log.e(msg, StackTrace.current);
        break;
      case Level.info:
        Log.i(msg);
        break;
      case Level.warning:
        Log.w(msg);
        break;
      default:
        Log.logPrint(msg);
    }
  };
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  static void appBack() => Utils.appBack();

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_precacheStaticIcons());
    });
  }

  Future<void> _precacheStaticIcons() async {
    final view = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
    final config = ImageConfiguration(
      bundle: rootBundle,
      devicePixelRatio: view?.devicePixelRatio ?? 1.0,
      platform: defaultTargetPlatform,
    );
    final assets = <String>{
      'assets/images/logo.png',
      for (final site in Sites.allSites.values) site.logo,
    };
    for (final path in assets) {
      if (!mounted) return;
      try {
        await _precacheAssetWithoutContext(AssetImage(path), config);
      } catch (_) {}
    }
  }

  static Future<void> _precacheAssetWithoutContext(
    ImageProvider provider,
    ImageConfiguration config,
  ) {
    final completer = Completer<void>();
    final stream = provider.resolve(config);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (ImageInfo image, bool sync) {
        if (!completer.isCompleted) {
          completer.complete();
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          image.dispose();
          stream.removeListener(listener);
        });
      },
      onError: (Object exception, StackTrace? stackTrace) {
        if (!completer.isCompleted) {
          completer.complete();
        }
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
    return completer.future;
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final styleController = AppStyleSettingController.instance;
      final settingsController = AppSettingsController.instance;
      final systemSeed = SystemAccentService.maybeInstance?.systemSeed.value;
      final seedColor = (styleController.isDynamic.value && systemSeed != null)
          ? systemSeed
          : Color(styleController.styleColor.value);
      final colorStyle = styleController.colorStyle.value;
      final fontFamily = styleController.curFontName.value;
      final liquidGlass = styleController.liquidGlassLevel.value.quality;

      return PrismApp(
        navigatorKey: AppRouter.navigatorKey,
        title: 'Golive',
        theme: AppTheme.buildThemeData(
          seedColor: seedColor,
          brightness: Brightness.light,
          style: colorStyle,
          fontFamily: fontFamily,
        ),
        darkTheme: AppTheme.buildThemeData(
          seedColor: seedColor,
          brightness: Brightness.dark,
          style: colorStyle,
          fontFamily: fontFamily,
        ),
        themeMode: AppSettingsController.resolveThemeMode(
          settingsController.themeMode.value,
        ),
        liquidGlass: liquidGlass,
        textScale: 1.0,
        locale: const Locale('zh', 'CN'),
        localizationsDelegates: const [
          AppPrismLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: const [Locale('zh', 'CN')],
        home: AppRouter.buildHome(),
        onGenerateRoute: AppRouter.onGenerateRoute,
        builder: (context, child) {
          final isDesktop = Platform.isWindows || Platform.isMacOS || Platform.isLinux;
          final appContent = LayoutBuilder(
            builder: (context, constraints) {
              final size = Size(constraints.maxWidth, constraints.maxHeight);
              return ViewScope(
                size: size,
                isMobile: size.width < 600,
                child: ScrollConfiguration(
                  behavior: const AppScrollBehavior(),
                  child: AppOverlayHost(
                    child: _GlobalInputShell(child: child!),
                  ),
                ),
              );
            },
          );
          if (!isDesktop) {
            return appContent;
          }
          return Column(
            children: [
              const PrismWindowTitleBar(),
              Expanded(child: appContent),
            ],
          );
        },
      );
    });
  }
}

class _GlobalInputShell extends StatelessWidget {
  const _GlobalInputShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        RawGestureDetector(
          excludeFromSemantics: true,
          gestures: <Type, GestureRecognizerFactory>{
            FourthButtonTapGestureRecognizer: GestureRecognizerFactoryWithHandlers<FourthButtonTapGestureRecognizer>(
              () => FourthButtonTapGestureRecognizer(),
              (FourthButtonTapGestureRecognizer instance) {
                instance.onTapDown = (TapDownDetails details) async {
                  if (AppOverlay.hasActiveOverlay) {
                    MyApp.appBack();
                    return;
                  }
                  if (!Platform.isAndroid && !Platform.isIOS) {
                    if (await windowManager.isFullScreen()) {
                      await windowManager.setFullScreen(false);
                      EventBus.instance.emit(EventBus.kEscapePressed, 0);
                      return;
                    }
                  }
                  AppRouter.maybePop();
                };
              },
            ),
          },
          child: _GlobalShortcutListener(child: child),
        ),
        if (!kReleaseMode)
          Positioned(
            right: 12,
            bottom: 100 + MediaQuery.viewPaddingOf(context).bottom,
            child: Opacity(
              opacity: 0.45,
              child: FilledButton(
                style: ButtonStyle.from(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                ),
                onPressed: () {
                  showSheet<void>(
                    context: context,
                    builder: (_) => const DebugLogPage(),
                  );
                },
                child: const Text('DEBUG LOG'),
              ),
            ),
          ),
      ],
    );
  }
}

class _FriendlyErrorWidget extends StatelessWidget {
  const _FriendlyErrorWidget();

  @override
  Widget build(BuildContext context) {
    final bgColor = const Color(0xFFFFE5E5);
    final fgColor = const Color(0xFF9E1C1C);
    final content = Center(
      child: Padding(
        padding: AppStyle.edgeInsetsA16,
        child: DecoratedBox(
          decoration: const ShapeDecoration(
            color: Color(0xE6FFE5E5),
            shape: AppShape.lg,
          ),
          child: Padding(
            padding: AppStyle.edgeInsetsA20,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(AppIcons.error, size: 32, color: fgColor),
                AppStyle.vGap8,
                Text(
                  '界面渲染遇到了一点问题',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: fgColor,
                    decoration: TextDecoration.none,
                  ),
                  textAlign: TextAlign.center,
                ),
                AppStyle.vGap4,
                Text(
                  '请尝试返回或重新打开页面',
                  style: TextStyle(
                    fontSize: 12,
                    color: fgColor.withValues(alpha: 0.8),
                    decoration: TextDecoration.none,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (Directionality.maybeOf(context) != null) {
      return ColoredBox(color: bgColor.withValues(alpha: 0.1), child: content);
    }
    return Directionality(
      textDirection: TextDirection.ltr,
      child: content,
    );
  }
}
