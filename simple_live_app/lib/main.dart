import 'dart:async';
import 'dart:io';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:hive_ce_flutter/adapters.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:simple_live_app/app/app_scroll_behavior.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/event_bus.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/app/utils/listen_fourth_button.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';
import 'package:simple_live_app/firebase_options.dart';
import 'package:simple_live_app/hive_registrar.g.dart';
import 'package:simple_live_app/modules/other/debug_log_page.dart';
import 'package:simple_live_app/modules/settings/appstyle_settings/appstyle_setting_controller.dart';
import 'package:simple_live_app/routes/app_analytics_observer.dart';
import 'package:simple_live_app/routes/app_pages.dart';
import 'package:simple_live_app/routes/route_path.dart';
import 'package:simple_live_app/services/changelog_service.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/firebase_service.dart' as app;
import 'package:simple_live_app/services/follow_block_service.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/history_service.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/services/migration_service.dart';
import 'package:simple_live_app/services/platform_service.dart';
import 'package:simple_live_app/services/proxy/proxy_service.dart';
import 'package:simple_live_app/services/playback/live_playback_audio_handler.dart';
import 'package:simple_live_app/services/playback/system_playback_hud.dart';
import 'package:simple_live_app/services/recording/recording_service.dart';
import 'package:simple_live_app/services/screen_awake_service.dart';
import 'package:simple_live_app/modules/live_room/player/recording_ui.dart';
import 'package:simple_live_app/services/secure_vault_service.dart';
import 'package:simple_live_app/services/stream_relay/stream_relay_service.dart';
import 'package:simple_live_app/services/translation/chat_translation_service.dart';
import 'package:simple_live_app/services/sync_service.dart';
import 'package:simple_live_app/services/window_service.dart';
import 'package:simple_live_app/widgets/status/app_loadding_widget.dart';
import 'package:livecore/livecore.dart';
import 'package:window_manager/window_manager.dart';

void main(List<String> arguments) async {
  // 参数**逐项扫描**，不依赖先后顺序：`-h -p` 与 `-p -h` 必须等价。
  final launch = _LaunchArgs.parse(arguments);
  var path = (await getApplicationSupportDirectory()).path;
  var isPortable = false;
  if (!Platform.isAndroid && !Platform.isIOS) {
    var pathPortable = p.join(p.dirname(Platform.resolvedExecutable), 'data_hive_ce');
    bool dirPortableExist = await Directory(pathPortable).exists();
    if (launch.help) {
      printHelp();
      return;
    }
    if (launch.portable || dirPortableExist) {
      path = pathPortable;
      isPortable = true;
    } else if (launch.unknown != null) {
      print("未知指令: ${launch.unknown}");
      printHelp();
      return;
    }
  }
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('zh_CN');
  if (kReleaseMode) {
    ErrorWidget.builder = (FlutterErrorDetails details) => const _FriendlyErrorWidget();
  }
  // init-queue:
  // window(first)->migration->media_kit->Hive->services->start
  // window(second)->open
  await RustLib.init();
  // await MigrationService.migrateData();
  MediaKit.ensureInitialized();
  await Hive.initFlutter(
    (!Platform.isAndroid && !Platform.isIOS) ? path : null,
  );
  //初始化服务
  await initServices(storageDir: path, isPortable: isPortable);
  // 系统媒体控制：AudioService.init 必须在 runApp 之前，且要等 Get.put 那批服务就位。
  // 五端各自走 audio_service 的平台实现（Android MediaSession / Apple Now Playing /
  // Windows SMTC / Linux MPRIS）；失败只降级成「没有系统媒体控制」，不挡启动。
  await SystemPlaybackHud.refresh();
  await initLivePlaybackAudioHandler();
  await initWindow();

  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  //设置状态栏为透明
  SystemUiOverlayStyle systemUiOverlayStyle = const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
  );
  SystemChrome.setSystemUIOverlayStyle(systemUiOverlayStyle);
  runApp(const MyApp());
}

/// 启动参数（顺序无关）。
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
      if (arg == "-p" || arg == "--portable") {
        portable = true;
      } else if (arg == "-h" || arg == "--help") {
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

/// 应用级快捷键兜底。
///
/// 之前这里在每次 build 时新建一个 `FocusNode`，既没有自动取得焦点，也没有
/// dispose；首页没有控件获得焦点时，Esc 可能根本到不了这条链。改为一个稳定的
/// 祖先 [Focus]：首帧后只有全树都没有焦点时才由它接管，绝不抢搜索框、播放器
/// 等页面自身的 `autofocus`。
///
/// 直播间视频区拿到焦点时，内层 `PlayerShortcuts` 会先消费同一个键并补上
/// 「离开直播间」这一级；其余页面由本层把 Esc 统一转成返回。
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

  /// Esc 的全局返回链：弹窗 → 桌面全屏 → 当前路由。
  ///
  /// 路由退栈统一走 `Utils.appBack()` 的 `maybePop`，所以关注页展开的搜索框
  /// 会先被页面自己的 `PopScope` 收起，搜索页、关注详情等普通页面则直接返回。
  static Future<void> _handleBackShortcut() async {
    if (SmartDialog.checkExist()) {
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
  print("-p ：便携版启动");
  print("--portable：便携版启动");
  print("-h：帮助");
}

Future initWindow() async {
  if (!(Platform.isMacOS || Platform.isWindows || Platform.isLinux)) {
    return;
  }
  await windowManager.ensureInitialized();
  WindowService.instance.init();
}

Future initServices({required String storageDir, required bool isPortable}) async {
  Hive.registerAdapters();

  //包信息
  Utils.packageInfo = await PackageInfo.fromPlatform();
  //本地存储
  Log.d("Init LocalStorage Service");
  await Get.put(LocalStorageService()).init();
  await Get.put(DBService()).init();
  await Get.put(SecureVaultService()).init(storageDir: storageDir, isPortable: isPortable);
  //初始化设置控制器
  await Get.put(AppSettingsController()).onInit();
  await Get.put(ProxyService()).init();
  await Get.put(ChangelogService()).init();

  await Get.put(AppStyleSettingController()).init();

  Get.put(FollowService());

  // platformService need migrate
  await MigrationService.migrateDataByVersion();

  Get.put(PlatformService());

  Get.put(SyncService());

  Get.put(HistoryService());

  Get.put(FollowBlockService());

  // 续流中转：斗鱼等平台直链带时效，由它接管「到期前重新取流」，避免断流。
  // 服务本身惰性启动（首次登记线路时才绑定本地端口）。
  Get.put(StreamRelayService());

  // 屏幕常亮：多开按路引用计数，最后一路释放才熄灭（见类注释）。
  Get.put(ScreenAwakeService());

  // 聊天区翻译：惰性使用，启动零网络开销。
  Get.put(ChatTranslationService());

  // 直播录制：全局唯一会话协调，启动后后台幂等扫描未完成任务。
  final recordingService = Get.put(
    RecordingService(
      onTaskCompleted: showRecordingCompletedNotice,
      onSpaceWarning: (msg) => SmartDialog.showToast(msg),
    ),
  );
  unawaited(recordingService.runStartupRecovery());

  // 移动平台不使用 windowManager
  if (!Platform.isAndroid && !Platform.isIOS) {
    Get.put(WindowService());
  }

  // only android use firebase
  if (Platform.isAndroid) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    Get.put(app.FirebaseService());
  }

  initCoreLog();
}

void initCoreLog() {
  //日志信息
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

  /// 桌面端返回：优先关闭 SmartDialog 弹窗
  static void appBack() => Utils.appBack();

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();
    // 启动预加载常用图标（应用 logo + 各平台 logo），避免首次渲染闪入。
    // 不能把根组件的 BuildContext 传给 precacheImage：它内部调用的
    // createLocalImageConfiguration(context) 会把 _MyAppState 永久订阅到
    // MediaQuery（devicePixelRatio / size），导致跨屏 DPI 变化或缩放窗口时
    // 整个根节点重建，进而触发 AnimatedTheme 整树重绘。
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
    return DynamicColorBuilder(builder: ((ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
      return Obx(() {
        final styleController = AppStyleSettingController.instance;
        final isDynamicColor = styleController.isDynamic.value;
        final styleColor = Color(styleController.styleColor.value);
        final fontFamily = styleController.curFontName.value;
        final ColorScheme lightColorScheme;
        final ColorScheme darkColorScheme;
        if (lightDynamic != null && darkDynamic != null && isDynamicColor) {
          lightColorScheme = lightDynamic;
          darkColorScheme = darkDynamic;
        } else {
          lightColorScheme = ColorScheme.fromSeed(
            seedColor: styleColor,
            brightness: Brightness.light,
            dynamicSchemeVariant: DynamicSchemeVariant.expressive,
          );
          darkColorScheme = ColorScheme.fromSeed(
            seedColor: styleColor,
            brightness: Brightness.dark,
            dynamicSchemeVariant: DynamicSchemeVariant.expressive,
          );
        }
        return GetMaterialApp(
          title: "Golive",
          theme: AppStyle.buildTheme(
            colorScheme: lightColorScheme,
            fontFamily: fontFamily,
          ),
          darkTheme: AppStyle.buildTheme(
            colorScheme: darkColorScheme,
            fontFamily: fontFamily,
          ),
          themeMode: ThemeMode.values[Get.find<AppSettingsController>().themeMode.value],
          // 桌面端放开鼠标拖拽：上下拖列表、左右拖切换平台标签，
          // 与移动端保持一致（默认行为只认触摸类指针，鼠标拖不动）。
          scrollBehavior: const AppScrollBehavior(),
          initialRoute: RoutePath.kIndex,
          getPages: AppPages.routes,
          //国际化
          locale: const Locale("zh", "CN"),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale("zh", "CN")],
          logWriterCallback: (text, {bool? isError}) {
            final sanitized = LogSanitizer.redactText(text);
            Log.addDebugLog(sanitized, (isError ?? false) ? Colors.red : Colors.grey);
            Log.writeLog(sanitized, (isError ?? false) ? Level.error : Level.info);
          },
          //debugShowCheckedModeBanner: false,
          navigatorObservers: [
            FlutterSmartDialog.observer,
            if (Platform.isAndroid || Platform.isIOS) AppAnalyticsObserver.observer,
          ],
          builder: FlutterSmartDialog.init(
            loadingBuilder: ((msg) => const AppLoaddingWidget()),
            //字体大小不跟随系统变化
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.0)),
              child: Stack(
                children: [
                  //侧键返回
                  RawGestureDetector(
                    excludeFromSemantics: true,
                    gestures: <Type, GestureRecognizerFactory>{
                      FourthButtonTapGestureRecognizer:
                          GestureRecognizerFactoryWithHandlers<FourthButtonTapGestureRecognizer>(
                        () => FourthButtonTapGestureRecognizer(),
                        (FourthButtonTapGestureRecognizer instance) {
                          instance.onTapDown = (TapDownDetails details) async {
                            //优先关闭 SmartDialog 弹窗
                            if (SmartDialog.checkExist()) {
                              MyApp.appBack();
                              return;
                            }
                            //如果处于全屏状态，退出全屏
                            if (!Platform.isAndroid && !Platform.isIOS) {
                              if (await windowManager.isFullScreen()) {
                                await windowManager.setFullScreen(false);
                                EventBus.instance.emit(EventBus.kEscapePressed, 0);
                                return;
                              }
                            }
                            Get.key.currentState?.maybePop();
                          };
                        },
                      ),
                    },
                    child: _GlobalShortcutListener(child: child!),
                  ),

                  //查看DEBUG日志按钮
                  //只在Debug、Profile模式显示
                  Visibility(
                    visible: !kReleaseMode,
                    child: Positioned(
                      right: 12,
                      bottom: 100 + context.mediaQueryViewPadding.bottom,
                      child: Opacity(
                        opacity: 0.4,
                        child: ElevatedButton(
                          child: const Text("DEBUG LOG"),
                          onPressed: () {
                            Get.bottomSheet(
                              const DebugLogPage(),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      });
    }));
  }
}

/// Release 模式下的友好组件错误兜底视图（替代空白灰块）。
class _FriendlyErrorWidget extends StatelessWidget {
  const _FriendlyErrorWidget();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bgColor = scheme.errorContainer.withValues(alpha: 0.6);
    final fgColor = scheme.onErrorContainer;
    final content = Center(
      child: Container(
        margin: AppStyle.edgeInsetsA16,
        padding: AppStyle.edgeInsetsA20,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: M3EShape.radiusLargeIncreased,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded, size: 32, color: fgColor),
            AppStyle.vGap8,
            Text(
              "界面渲染遇到了一点问题",
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: fgColor,
              ),
              textAlign: TextAlign.center,
            ),
            AppStyle.vGap4,
            Text(
              "请尝试返回或重新打开页面",
              style: TextStyle(
                fontSize: 12,
                color: fgColor.withValues(alpha: 0.8),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
    if (Directionality.maybeOf(context) != null) {
      return content;
    }
    return Directionality(
      textDirection: TextDirection.ltr,
      child: content,
    );
  }
}
