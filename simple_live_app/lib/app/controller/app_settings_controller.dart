import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:prism_ui/theme_data.dart' show ThemeMode;
import 'package:simple_live_app/app/event_bus.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/follow_snapshot.dart';
import 'package:simple_live_app/models/layout/multi_play_layout.dart';
import 'package:simple_live_app/models/layout/sidebar_layout.dart';
import 'package:simple_live_app/models/shortcut_binding.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';
import 'package:simple_live_app/modules/live_room/player/player_layout.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/services/proxy/proxy_models.dart';
import 'package:simple_live_app/services/recording/recording_models.dart';
import 'package:simple_live_app/services/translation/chat_translation_models.dart';

class AppSettingsController extends GetxController {
  static AppSettingsController get instance => Get.find<AppSettingsController>();

  /// 桌面端
  static bool get isDesktop => Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  /// 缩放模式
  var scaleMode = 0.obs;

  var aspectByUser = (16 / 9).obs;

  var aspectWidth = 16.obs;

  var aspectHeight = 9.obs;

  /// 显示模式
  /// * [0] 跟随系统
  /// * [1] 浅色模式
  /// * [2] 深色模式
  var themeMode = 0.obs;

  /// 主题索引归一化（越界按「跟随系统」处理）
  static int normalizeThemeModeIndex(int index) => (index >= 0 && index < ThemeMode.values.length) ? index : 0;

  /// 主题索引对应的 [ThemeMode]
  static ThemeMode resolveThemeMode(int index) => ThemeMode.values[normalizeThemeModeIndex(index)];

  /// 当前主题索引（已归一化，可安全用于索引 [ThemeMode.values]）
  int get themeModeIndex => normalizeThemeModeIndex(themeMode.value);

  /// 应用当前是否应使用深色主题。
  /// [platformDark] 为系统深浅色，仅在「跟随系统」时参与判断。
  /// 主题判定统一放在这里，避免各处重复解析（注意 material_ui 与 flutter
  /// 各自定义了同名的 ThemeMode 类型，跨库比较会失效）。
  bool shouldUseDarkTheme({required bool platformDark}) => switch (resolveThemeMode(themeMode.value)) {
        ThemeMode.dark => true,
        ThemeMode.light => false,
        ThemeMode.system => platformDark,
      };

  /// 主题模式统一由本控制器持有，其它地方（设置页、Windows 标题栏等）
  /// 必须通过此方法修改，避免出现多份互不同步的主题状态
  void setThemeMode(int e) {
    final index = normalizeThemeModeIndex(e);
    themeMode.value = index;
    LocalStorageService.instance.setValue(LocalStorageService.kThemeMode, index);
  }

  var firstRun = false;

  var dbVer = 0;

  var dbPath = "";

  @override
  Future<void> onInit() async {
    // 存量数据可能越界，统一走归一化，避免 main.dart 的
    // ThemeMode.values[...] 在启动时抛 RangeError
    themeMode.value = normalizeThemeModeIndex(
      LocalStorageService.instance.getValue(LocalStorageService.kThemeMode, 0),
    );
    // 旧版本只有「悬浮玻璃导航栏」开关，再往后是 0/1/2 的样式枚举。
    // 整合后悬浮玻璃不再是独立样式，旧值 2（悬浮玻璃）与早期开关一律迁移为
    // 样式 1（悬浮 dock）。
    final legacyGlassNavBar = LocalStorageService.instance.getValue(LocalStorageService.kFloatingGlassNavBar, false);
    final storedNavBarStyle = LocalStorageService.instance.getNullValue<int>(LocalStorageService.kNavBarStyle, null);
    final resolvedNavBarStyle =
        (storedNavBarStyle == null && legacyGlassNavBar) || storedNavBarStyle == 2 ? 1 : (storedNavBarStyle ?? 0);
    navBarStyle.value = resolvedNavBarStyle >= 1 ? 1 : 0;
    hideTopBar.value = LocalStorageService.instance.getValue(LocalStorageService.kHideTopBar, hideTopBar.value);
    hideBottomBar.value =
        LocalStorageService.instance.getValue(LocalStorageService.kHideBottomBar, hideBottomBar.value);
    barHideType.value = LocalStorageService.instance.getValue(LocalStorageService.kBarHideType, barHideType.value);
    firstRun = LocalStorageService.instance.getValue(LocalStorageService.kFirstRun, true);
    danmuSize.value = LocalStorageService.instance.getValue(LocalStorageService.kDanmuSize, 16.0);
    danmuOpacity.value = LocalStorageService.instance.getValue(LocalStorageService.kDanmuOpacity, 1.0);
    danmuArea.value = LocalStorageService.instance.getValue(LocalStorageService.kDanmuArea, 0.8);
    danmuSpeed.value = LocalStorageService.instance.getValue(LocalStorageService.kDanmuSpeed, 10.0);
    danmuEnable.value = LocalStorageService.instance.getValue(LocalStorageService.kDanmuEnable, true);
    danmuFormatColorEnable.value =
        LocalStorageService.instance.getValue(LocalStorageService.kDanmuFormatColorEnable, false);
    danmakuMaskEnable.value = LocalStorageService.instance.getValue(LocalStorageService.kDanmakuMaskEnable, false);
    danmakuMergeEnable.value = LocalStorageService.instance.getValue(LocalStorageService.kDanmakuMergeEnable, true);
    danmuStrokeWidth.value = LocalStorageService.instance.getValue(LocalStorageService.kDanmuStrokeWidth, 2.0);
    danmuTopMargin.value = LocalStorageService.instance.getValue(LocalStorageService.kDanmuTopMargin, 0.0);
    danmuBottomMargin.value = LocalStorageService.instance.getValue(LocalStorageService.kDanmuBottomMargin, 0.0);
    danmuFontWeight.value = LocalStorageService.instance.getValue(
        LocalStorageService.kDanmuFontWeight,
        // ignore: deprecated_member_use
        FontWeight.normal.index);
    // limit of canvas_danmaku interface, there is bug if change index to value
    // and now, value was set 0..8, the value needs ..=FontWeight[index] after
    // migration, so marked it, next migration depends on canvas_danmaku upgrade
    danmakuFontClamped.value = LocalStorageService.instance.getValue(LocalStorageService.kDanmakuFontClamped, false);
    danmakuFontClampUpSens.value =
        LocalStorageService.instance.getValue(LocalStorageService.kDanmakuFontClampUpSens, 9.0);
    danmakuFontClampDownSens.value =
        LocalStorageService.instance.getValue(LocalStorageService.kDanmakuFontClampDownSens, 5.0);

    hardwareDecode.value = LocalStorageService.instance.getValue(LocalStorageService.kHardwareDecode, true);
    chatTextSize.value = LocalStorageService.instance.getValue(LocalStorageService.kChatTextSize, 14.0);

    chatTextGap.value = LocalStorageService.instance.getValue(LocalStorageService.kChatTextGap, 4.0);

    chatTranslateEnabled.value =
        LocalStorageService.instance.getValue(LocalStorageService.kChatTranslateEnabled, false);

    chatTranslateScope.value = ChatTranslateScope.fromStorage(
      LocalStorageService.instance.getValue(
        LocalStorageService.kChatTranslateScope,
        ChatTranslateScope.overseasOnly.storageValue,
      ),
    ).storageValue;

    chatTranslateTargetLang.value = ChatTranslationLanguage.normalize(
      LocalStorageService.instance.getValue(
        LocalStorageService.kChatTranslateTargetLang,
        ChatTranslationLanguage.defaultCode,
      ),
    );

    chatTranslateDisplayMode.value = ChatTranslateDisplayMode.fromStorage(
      LocalStorageService.instance.getValue(
        LocalStorageService.kChatTranslateDisplayMode,
        ChatTranslateDisplayMode.bilingual.storageValue,
      ),
    ).storageValue;

    chatTranslateModel.value = IndexTranslateModel.normalize(
      LocalStorageService.instance.getValue(
        LocalStorageService.kChatTranslateModel,
        IndexTranslateModel.kDefaultModel,
      ),
    );

    // 本机窗口宽度可能变过，存量值统一夹回可用范围，避免拖到极值的记录
    // 在窄窗里把视频区挤没。
    roomSidebarWidth.value = LocalStorageService.instance
        .getValue(
          LocalStorageService.kLiveRoomSidebarWidth,
          kMultiPlayChromeWidth,
        )
        .clamp(kLiveRoomSidebarMinWidth, kLiveRoomSidebarMaxWidth)
        .toDouble();

    qualityLevel.value = LocalStorageService.instance.getValue(LocalStorageService.kQualityLevel, 2);
    qualityLevelCellular.value = LocalStorageService.instance.getValue(LocalStorageService.kQualityLevelCellular, 1);

    autoExitEnable.value = LocalStorageService.instance.getValue(LocalStorageService.kAutoExitEnable, false);

    autoExitDuration.value = LocalStorageService.instance.getValue(LocalStorageService.kAutoExitDuration, 60);

    roomAutoExitDuration.value = LocalStorageService.instance.getValue(LocalStorageService.kRoomAutoExitDuration, 60);

    playerCompatMode.value = LocalStorageService.instance.getValue(LocalStorageService.kPlayerCompatMode, false);

    playerAutoPause.value = LocalStorageService.instance.getValue(LocalStorageService.kPlayerAutoPause, false);

    // 默认开：五个系统（TV 除外）都有媒体面，它在桌面端就是最小化后唯一的播放入口；
    // 移动端它还承载前台服务那条通知——它决定「通知栏/锁屏有没有控制」，
    // 而「切后台是否继续出声」另由「进入后台自动暂停」决定。
    final storedMediaControls = LocalStorageService.instance.getValue(LocalStorageService.kMediaControls, true);
    // WebDAV 恢复也走这个入口（值改了但不经过 setter）：补发一次事件，让直播间
    // 立刻重挂/摘除，而不是停在旧状态直到下一次播放事件。
    if (mediaControls.value != storedMediaControls) {
      mediaControls.value = storedMediaControls;
      EventBus.instance.emit(EventBus.kMediaControlsChanged, storedMediaControls);
    }

    playerForceHttps.value = LocalStorageService.instance.getValue(LocalStorageService.kPlayerForceHttps, false);

    douyinHlsFirst.value = LocalStorageService.instance.getValue(LocalStorageService.kDouyinHlsFirst, false);

    cdnStartupOptimize.value = LocalStorageService.instance.getValue(LocalStorageService.kCdnStartupOptimize, false);

    cdnStallAutoOptimize.value =
        LocalStorageService.instance.getValue(LocalStorageService.kCdnStallAutoOptimize, false);

    autoFullScreen.value = LocalStorageService.instance.getValue(LocalStorageService.kAutoFullScreen, false);

    verticalDragLock.value = LocalStorageService.instance.getValue(LocalStorageService.kVerticalDragLock, false);

    keyboardControl.value = LocalStorageService.instance.getValue(LocalStorageService.kKeyboardControl, true);

    loadAggregateSearchEnabled();

    loadShortcuts();

    loadPlayerLayout();

    // 「自定义键位」开关比覆盖表晚出现：从旧版本升上来的用户覆盖表里已经有内容，
    // 若缺省按「关」处理，他们之前改的键会静默失效。所以缺省值取「覆盖表是否为空」，
    // 一旦用户拨过这个开关，就以磁盘上的值为准。
    shortcutCustom.value = LocalStorageService.instance.getValue(
      LocalStorageService.kPlayerShortcutsCustom,
      shortcutOverrides.value.isNotEmpty,
    );

    // ignore: invalid_use_of_protected_member
    shieldList.value = LocalStorageService.instance.shieldBox.values.toSet();

    scaleMode.value = LocalStorageService.instance.getValue(
      LocalStorageService.kPlayerScaleMode,
      0,
    );

    aspectByUser.value = LocalStorageService.instance.getValue(
      LocalStorageService.kPlayerAspectByUser,
      16 / 9,
    );

    aspectWidth.value = LocalStorageService.instance.getValue(
      LocalStorageService.kPlayerAspectWidth,
      16,
    );

    aspectHeight.value = LocalStorageService.instance.getValue(
      LocalStorageService.kPlayerAspectHeight,
      9,
    );

    playerVolume.value = LocalStorageService.instance.getValue(
      LocalStorageService.kPlayerVolume,
      100.0,
    );
    playerMaxVolume.value = LocalStorageService.instance.getValue(
      LocalStorageService.kPlayerMaxVolume,
      100,
    );
    // 存量数据可能越界（上限在别处被调低过而我们只在 setPlayerMaxVolume 夹一次）：
    // 夹回上限再落盘。不夹的话读数会按 130% 显示，而 mpv 对超过 volume-max 的
    // volume 是拒绝写入，肉眼读数与实际出声会对不上。
    if (playerVolume.value > playerMaxVolume.value) {
      setPlayerVolume(playerMaxVolume.value.toDouble());
    }
    // 静音记忆：正常有值就记当前音量；冷启动就是静音态（0）时退回上限，交给
    // `volumeBeforeMute` 的约定（否则会停在字段默认的 100——上限 130 时点取消
    // 静音只回到 100，与旧行为不一致）。
    _volumeBeforeMute = playerVolume.value > 0.001 ? playerVolume.value : playerMaxVolume.value.toDouble();
    pipHideDanmu.value = LocalStorageService.instance.getValue(LocalStorageService.kPIPHideDanmu, true);
    pipLockAspect.value = LocalStorageService.instance.getValue(LocalStorageService.kPipLockAspect, true);

    windowMaxAuto.value = LocalStorageService.instance.getValue(LocalStorageService.kWindowMaxAuto, false);
    windowMaxState.value = LocalStorageService.instance.getValue(LocalStorageService.kWindowMaxState, false);

    windowPipX.value = LocalStorageService.instance.getValue(LocalStorageService.kWindowPipX, 0.0);
    windowPipY.value = LocalStorageService.instance.getValue(LocalStorageService.kWindowPipY, 0.0);
    windowPipWidth.value = LocalStorageService.instance.getValue(LocalStorageService.kWindowPipWidth, 400.0);
    windowPipHeight.value = LocalStorageService.instance.getValue(LocalStorageService.kWindowPipHeight, 225.0);

    bilibiliLoginTip.value = LocalStorageService.instance.getValue(LocalStorageService.kBilibiliLoginTip, true);

    playerBufferSize.value = LocalStorageService.instance.getValue(LocalStorageService.kPlayerBufferSize, 32);
    final storage = LocalStorageService.instance;
    timeShiftEnabled.value = storage.getValue(LocalStorageService.kTimeShiftEnabled, false);
    final seconds = storage.getValue(LocalStorageService.kTimeShiftSeconds, 60);
    final budget = storage.getValue(LocalStorageService.kTimeShiftMiB, 64);
    timeShiftSeconds.value = timeShiftDurations.contains(seconds) ? seconds : 60;
    timeShiftMiB.value = timeShiftBudgets.contains(budget) ? budget : 64;

    final rawRecMode = storage.getNullValue<int>(LocalStorageService.kRecordingContentMode, null);
    recordingContentMode.value = RecordingContentMode.fromStorageValue(rawRecMode)?.storageValue;
    recordingDirectory.value = storage.getValue(LocalStorageService.kRecordingDirectory, '');

    proxyMode.value = ProxyMode.fromStorage(
      storage.getValue(LocalStorageService.kProxyMode, ProxyMode.system.storageValue),
    ).storageValue;
    proxyType.value = ProxyProtocol.fromStorage(
      storage.getValue(LocalStorageService.kProxyType, ProxyProtocol.http.storageValue),
    ).storageValue;
    proxyHost.value = storage.getValue(LocalStorageService.kProxyHost, '');
    final storedProxyPort = storage.getValue(LocalStorageService.kProxyPort, 7897);
    proxyPort.value = (storedProxyPort >= 1 && storedProxyPort <= 65535) ? storedProxyPort : 7897;
    proxyBypass.value = storage.getValue(LocalStorageService.kProxyBypass, '');

    logEnable.value = LocalStorageService.instance.getValue(LocalStorageService.kLogEnable, false);
    if (logEnable.value) {
      Log.initWriter();
    }

    firebaseEnable.value = LocalStorageService.instance.getValue(LocalStorageService.kFirebaseEnable, false);

    customPlayerOutput.value = LocalStorageService.instance.getValue(LocalStorageService.kCustomPlayerOutput, false);

    videoOutputDriver.value = LocalStorageService.instance.getValue(
      LocalStorageService.kVideoOutputDriver,
      Platform.isAndroid ? "mediacodec_embed" : "libmpv",
    );

    audioOutputDriver.value = LocalStorageService.instance.getValue(
      LocalStorageService.kAudioOutputDriver,
      Platform.isAndroid
          ? "audiotrack"
          : Platform.isLinux
              ? "pulse"
              : Platform.isWindows
                  ? "wasapi"
                  : Platform.isIOS
                      ? "audiounit"
                      : Platform.isMacOS
                          ? "coreaudio"
                          : "sdl",
    );

    videoHardwareDecoder.value = LocalStorageService.instance.getValue(
      LocalStorageService.kVideoHardwareDecoder,
      Platform.isAndroid ? "mediacodec" : "auto",
    );

    videoDoubleBuffering.value = LocalStorageService.instance.getValue(
      LocalStorageService.kVideoDoubleBuffering,
      false,
    );

    multiPlayDuckVolume.value = LocalStorageService.instance.getValue(
      LocalStorageService.kMultiPlayDuckVolume,
      0.3,
    );

    multiPlayDuckEnabled.value = LocalStorageService.instance.getValue(
      LocalStorageService.kMultiPlayDuckEnable,
      false,
    );

    multiPlayTileBufferSize.value = LocalStorageService.instance.getValue(
      LocalStorageService.kMultiPlayTileBufferSize,
      16,
    );

    multiPlayTileDanmaku.value = LocalStorageService.instance.getValue(
      LocalStorageService.kMultiPlayTileDanmaku,
      true,
    );

    // 「默认路数」不给存储层的默认值，而是先读成 null 交给
    // `resolveDefaultMultiPlayTiles` 按平台预填：桌面 4、移动 2。
    // 直接在这里写死一个数会让移动端也拿到 4（然后被布局引擎折格），
    // 写死成 2 又会让桌面端永远只能开两路。
    multiPlayDefaultTiles.value = resolveDefaultMultiPlayTiles(
      isDesktop: isDesktop,
      stored: LocalStorageService.instance.getValue<int?>(
        LocalStorageService.kMultiPlayDefaultTiles,
        null,
      ),
    );

    enableRtxVsr.value = LocalStorageService.instance.getValue(
      LocalStorageService.kEnableRtxVsr,
      false,
    );

    volumeNormalize.value = LocalStorageService.instance.getValue(
      LocalStorageService.kVolumeNormalize,
      true,
    );

    osdBackend.value = LocalStorageService.instance.getValue(
      LocalStorageService.kOSDBackend,
      "app",
    );

    autoUpdateFollowEnable.value =
        LocalStorageService.instance.getValue(LocalStorageService.kAutoUpdateFollowEnable, true);

    autoUpdateFollowDuration.value =
        LocalStorageService.instance.getValue(LocalStorageService.kUpdateFollowDuration, 10);

    updateFollowThreadCount.value =
        LocalStorageService.instance.getValue(LocalStorageService.kUpdateFollowThreadCount, 4);

    followSnapshotEnable.value =
        LocalStorageService.instance.getValue(LocalStorageService.kFollowSnapshotEnable, false);

    dormancyThreshold.value = LocalStorageService.instance.getValue(LocalStorageService.kDormancyThreshold, 0);

    // danmaku-去重参数
    danmuFrequencyControl.value =
        LocalStorageService.instance.getValue(LocalStorageService.kDanmuFrequencyControl, false);

    danmuMaxFrequency.value = LocalStorageService.instance.getValue(LocalStorageService.kDanmuMaxFrequency, 3);

    danmuTextNormalization.value =
        LocalStorageService.instance.getValue(LocalStorageService.kDanmuTextNormalization, true);

    danmuWindowMs.value = LocalStorageService.instance.getValue(LocalStorageService.kDanmuWindowMs, 15);
    dbVer = LocalStorageService.instance.getValue(LocalStorageService.kHiveDbVer, 10708);

    followSortMethod.value = SortMethodStore.fromStore(LocalStorageService.instance
        .getValue(LocalStorageService.kFollowSortMethod, SortMethod.watchDuration.storeValue));

    followStyleNotGrid.value = LocalStorageService.instance.getValue(LocalStorageService.kFollowStyleNotGrid, true);

    followGroupBySite.value = LocalStorageService.instance.getValue(LocalStorageService.kFollowGroupBySite, false);

    hideOfflineFollow.value = LocalStorageService.instance.getValue(LocalStorageService.kHideOfflineFollow, false);

    // 默认**显示**快速取关按钮（`false`）。
    // 上游默认是 `true`（隐藏），但关注页上下两段同屏时，隐藏状态下取关只能靠长按
    // 弹底部菜单，取关路径太长（用户实测反馈）。保留开关本身，想要清爽列表的仍可自行打开。
    hideRemoveFollowButton.value = LocalStorageService.instance.getValue(LocalStorageService.kHideRemoveFollow, false);

    followSnapshot = LocalStorageService.instance.getNullValue(LocalStorageService.kFollowSnapshot, null);

    initSiteSort();
    // 依赖 siteSort：必须排在 initSiteSort() 之后。
    initFollowSiteGroupSites();
    initHomeSort();
    await initDataPath();

    super.onInit();
  }

  Future<void> initDataPath() async {
    dbPath = (await getApplicationSupportDirectory()).path;
    if (!Platform.isAndroid && !Platform.isIOS) {
      // linux 应该有问题，但我不熟悉，先这么写
      var pathPortable = p.join(p.dirname(Platform.resolvedExecutable), 'data_hive_ce');
      bool dirPortableExist = await Directory(pathPortable).exists();
      if (dirPortableExist) {
        dbPath = pathPortable;
      }
    }
  }

  void initSiteSort() {
    var sort = LocalStorageService.instance
        .getValue(
          LocalStorageService.kSiteSort,
          Sites.allSites.keys.join(","),
        )
        .split(",");
    //如果数量与allSites的数量不一致，将缺失的添加上
    if (sort.length != Sites.allSites.length) {
      var keys = Sites.allSites.keys.toList();
      for (var i = 0; i < keys.length; i++) {
        if (!sort.contains(keys[i])) {
          sort.add(keys[i]);
        }
      }
    }

    siteSort.value = sort;
  }

  void initHomeSort() {
    var sort = LocalStorageService.instance
        .getValue(
          LocalStorageService.kHomeSort,
          Constant.allHomePages.keys.join(","),
        )
        .split(",");
    //如果数量与allSites的数量不一致，将缺失的添加上
    if (sort.length != Constant.allHomePages.length) {
      var keys = Constant.allHomePages.keys.toList();
      for (var i = 0; i < keys.length; i++) {
        if (!sort.contains(keys[i])) {
          sort.add(keys[i]);
        }
      }
    }

    homeSort.value = sort;
  }

  void setNoFirstRun() {
    LocalStorageService.instance.setValue(LocalStorageService.kFirstRun, false);
  }

  /// 底部导航栏样式（见 [LocalStorageService.kNavBarStyle]）
  /// * [0] 标准
  /// * [1] 悬浮 dock
  var navBarStyle = 0.obs;

  void setNavBarStyle(int e) {
    navBarStyle.value = e >= 1 ? 1 : 0;
    LocalStorageService.instance.setValue(LocalStorageService.kNavBarStyle, navBarStyle.value);
  }

  /// 首页顶栏收起（移动端默认开启）
  var hideTopBar = (!isDesktop).obs;

  void setHideTopBar(bool e) {
    hideTopBar.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kHideTopBar, e);
  }

  /// 首页底栏收起（移动端默认开启）
  var hideBottomBar = (!isDesktop).obs;

  void setHideBottomBar(bool e) {
    hideBottomBar.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kHideBottomBar, e);
  }

  /// 顶/底栏收起类型
  /// * [0] 即时
  /// * [1] 同步
  var barHideType = 1.obs;

  void setBarHideType(int e) {
    barHideType.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kBarHideType, e);
  }

  var hardwareDecode = true.obs;

  void setHardwareDecode(bool e) {
    hardwareDecode.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kHardwareDecode, e);
  }

  var chatTextSize = 14.0.obs;

  void setChatTextSize(double e) {
    chatTextSize.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kChatTextSize, e);
  }

  var chatTextGap = 4.0.obs;

  void setChatTextGap(double e) {
    chatTextGap.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kChatTextGap, e);
  }

  /// 聊天区自动翻译开关（默认关闭，不主动外发聊天文本）。
  var chatTranslateEnabled = false.obs;

  void setChatTranslateEnabled(bool e) {
    chatTranslateEnabled.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kChatTranslateEnabled, e);
  }

  /// 聊天区自动翻译生效范围（默认仅海外平台）。
  var chatTranslateScope = ChatTranslateScope.overseasOnly.storageValue.obs;

  void setChatTranslateScope(int e) {
    final normalized = ChatTranslateScope.fromStorage(e).storageValue;
    chatTranslateScope.value = normalized;
    LocalStorageService.instance.setValue(LocalStorageService.kChatTranslateScope, normalized);
  }

  /// 聊天区翻译目标语言代码（默认简体中文）。
  var chatTranslateTargetLang = ChatTranslationLanguage.defaultCode.obs;

  void setChatTranslateTargetLang(String code) {
    final normalized = ChatTranslationLanguage.normalize(code);
    chatTranslateTargetLang.value = normalized;
    LocalStorageService.instance.setValue(LocalStorageService.kChatTranslateTargetLang, normalized);
  }

  /// 聊天区译文展示模式（默认双语对照）。
  var chatTranslateDisplayMode = ChatTranslateDisplayMode.bilingual.storageValue.obs;

  void setChatTranslateDisplayMode(int mode) {
    final normalized = ChatTranslateDisplayMode.fromStorage(mode).storageValue;
    chatTranslateDisplayMode.value = normalized;
    LocalStorageService.instance.setValue(LocalStorageService.kChatTranslateDisplayMode, normalized);
  }

  /// 聊天区翻译模型（默认 Index-Translate-2B）。
  var chatTranslateModel = IndexTranslateModel.kDefaultModel.obs;

  void setChatTranslateModel(String model) {
    final normalized = IndexTranslateModel.normalize(model);
    chatTranslateModel.value = normalized;
    LocalStorageService.instance.setValue(LocalStorageService.kChatTranslateModel, normalized);
  }

  /// 直播间横屏聊天侧栏宽度。
  ///
  /// 拖动过程中以 `persist: false` 高频更新内存值（每像素都写一次 Hive 没必要），
  /// 松手时再落盘。默认值与多开窗口下限预留的 chrome 宽同源。
  var roomSidebarWidth = kMultiPlayChromeWidth.obs;

  void setRoomSidebarWidth(double e, {bool persist = true}) {
    final clamped = e
        .clamp(
          kLiveRoomSidebarMinWidth,
          kLiveRoomSidebarMaxWidth,
        )
        .toDouble();
    roomSidebarWidth.value = clamped;
    if (persist) {
      LocalStorageService.instance.setValue(
        LocalStorageService.kLiveRoomSidebarWidth,
        clamped,
      );
    }
  }

  var danmuSize = 16.0.obs;

  void setDanmuSize(double e) {
    danmuSize.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDanmuSize, e);
  }

  var danmuSpeed = 10.0.obs;

  void setDanmuSpeed(double e) {
    danmuSpeed.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDanmuSpeed, e);
  }

  var danmuArea = 0.8.obs;

  void setDanmuArea(double e) {
    danmuArea.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDanmuArea, e);
  }

  var danmuOpacity = 1.0.obs;

  void setDanmuOpacity(double e) {
    danmuOpacity.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDanmuOpacity, e);
  }

  var danmuEnable = true.obs;

  void setDanmuEnable(bool e) {
    danmuEnable.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDanmuEnable, e);
  }

  var danmuFormatColorEnable = false.obs;

  void setDanmuFormatColorEnable(bool e) {
    danmuFormatColorEnable.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDanmuFormatColorEnable, e);
  }

  var danmakuMaskEnable = false.obs;

  void setDanmakuMaskEnable(bool e) {
    danmakuMaskEnable.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDanmakuMaskEnable, e);
  }

  /// 去重模式：开=同一窗口内的重复弹幕合并成一条并显示次数（保留热闹氛围），
  /// 关=直接屏蔽重复弹幕（旧行为）。仅在 [danmakuMaskEnable] 开启时生效。
  var danmakuMergeEnable = true.obs;

  void setDanmakuMergeEnable(bool e) {
    danmakuMergeEnable.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDanmakuMergeEnable, e);
  }

  var danmuStrokeWidth = 2.0.obs;

  void setDanmuStrokeWidth(double e) {
    danmuStrokeWidth.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDanmuStrokeWidth, e);
  }

  // ignore: deprecated_member_use
  var danmuFontWeight = FontWeight.normal.index.obs;

  void setDanmuFontWeight(int e) {
    danmuFontWeight.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDanmuFontWeight, e);
  }

  var danmakuFontClamped = false.obs;
  void setDanmakuFontClamped(bool e) {
    danmakuFontClamped.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDanmakuFontClamped, e);
  }

  var danmakuFontClampUpSens = 9.0.obs;
  void setDanmakuFontClampUpSens(double e) {
    danmakuFontClampUpSens.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDanmakuFontClampUpSens, e);
  }

  var danmakuFontClampDownSens = 5.0.obs;
  void setDanmakuFontClampDownSens(double e) {
    danmakuFontClampDownSens.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDanmakuFontClampDownSens, e);
  }

  var qualityLevel = 1.obs;

  void setQualityLevel(int level) {
    qualityLevel.value = level;
    LocalStorageService.instance.setValue(LocalStorageService.kQualityLevel, level);
  }

  var qualityLevelCellular = 1.obs;

  void setQualityLevelCellular(int level) {
    qualityLevelCellular.value = level;
    LocalStorageService.instance.setValue(LocalStorageService.kQualityLevelCellular, level);
  }

  var autoExitEnable = false.obs;

  void setAutoExitEnable(bool e) {
    autoExitEnable.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kAutoExitEnable, e);
  }

  var autoExitDuration = 60.obs;

  void setAutoExitDuration(int e) {
    autoExitDuration.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kAutoExitDuration, e);
  }

  var roomAutoExitDuration = 60.obs;

  void setRoomAutoExitDuration(int e) {
    roomAutoExitDuration.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kRoomAutoExitDuration, e);
  }

  var playerCompatMode = false.obs;

  void setPlayerCompatMode(bool e) {
    playerCompatMode.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kPlayerCompatMode, e);
  }

  var playerBufferSize = 32.obs;

  static const timeShiftDurations = [30, 60, 120, 180, 300];
  static const timeShiftBudgets = [32, 64, 128, 256, 512];
  final timeShiftEnabled = false.obs;
  final timeShiftSeconds = 60.obs;
  final timeShiftMiB = 64.obs;

  void setTimeShiftEnabled(bool value) {
    timeShiftEnabled.value = value;
    LocalStorageService.instance.setValue(LocalStorageService.kTimeShiftEnabled, value);
  }

  void setTimeShiftSeconds(int value) {
    if (!timeShiftDurations.contains(value)) return;
    timeShiftSeconds.value = value;
    LocalStorageService.instance.setValue(LocalStorageService.kTimeShiftSeconds, value);
  }

  void setTimeShiftMiB(int value) {
    if (!timeShiftBudgets.contains(value)) return;
    timeShiftMiB.value = value;
    LocalStorageService.instance.setValue(LocalStorageService.kTimeShiftMiB, value);
  }

  /// 直播录制内容偏好：null 表示首次询问，其余值见 [RecordingContentMode]。
  final RxnInt recordingContentMode = RxnInt();

  /// 直播录制自定义保存目录（空串表示使用平台默认目录）。
  final RxString recordingDirectory = ''.obs;

  /// 应用内代理模式（默认跟随系统代理）。
  final RxInt proxyMode = ProxyMode.system.storageValue.obs;

  /// 自定义代理协议（HTTP / SOCKS5）。
  final RxInt proxyType = ProxyProtocol.http.storageValue.obs;

  /// 自定义代理服务器地址。
  final RxString proxyHost = ''.obs;

  /// 自定义代理端口。
  final RxInt proxyPort = 7897.obs;

  /// 绕过代理（直连）规则文本。
  final RxString proxyBypass = ''.obs;

  void setProxyMode(int mode) {
    final normalized = ProxyMode.fromStorage(mode).storageValue;
    proxyMode.value = normalized;
    LocalStorageService.instance.setValue(LocalStorageService.kProxyMode, normalized);
  }

  void setProxyType(int type) {
    final normalized = ProxyProtocol.fromStorage(type).storageValue;
    proxyType.value = normalized;
    LocalStorageService.instance.setValue(LocalStorageService.kProxyType, normalized);
  }

  void setProxyHost(String host) {
    final normalized = host.trim();
    proxyHost.value = normalized;
    LocalStorageService.instance.setValue(LocalStorageService.kProxyHost, normalized);
  }

  void setProxyPort(int port) {
    final clamped = port.clamp(1, 65535);
    proxyPort.value = clamped;
    LocalStorageService.instance.setValue(LocalStorageService.kProxyPort, clamped);
  }

  void setProxyBypass(String bypass) {
    final normalized = bypass.trim();
    proxyBypass.value = normalized;
    LocalStorageService.instance.setValue(LocalStorageService.kProxyBypass, normalized);
  }

  void setRecordingContentMode(int? mode) {
    final normalized = RecordingContentMode.fromStorageValue(mode)?.storageValue;
    recordingContentMode.value = normalized;
    if (normalized == null) {
      LocalStorageService.instance.removeValue(LocalStorageService.kRecordingContentMode);
    } else {
      LocalStorageService.instance.setValue(LocalStorageService.kRecordingContentMode, normalized);
    }
  }

  void setRecordingDirectory(String path) {
    final normalized = path.trim();
    recordingDirectory.value = normalized;
    LocalStorageService.instance.setValue(LocalStorageService.kRecordingDirectory, normalized);
  }

  void setPlayerBufferSize(int e) {
    playerBufferSize.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kPlayerBufferSize, e);
  }

  var playerAutoPause = false.obs;

  void setPlayerAutoPause(bool e) {
    playerAutoPause.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kPlayerAutoPause, e);
  }

  /// 系统媒体控制：是否把当前直播间投影到系统媒体面——Android 的媒体通知与
  /// 锁屏、Apple 的 Now Playing、Windows 的 SMTC、Linux 的 MPRIS。
  ///
  /// 默认**开**：桌面端没有这个开关以外的播放入口，关掉等于最小化后无从控制。
  ///
  /// 移动端没有第二个开关：媒体会话本身就是前台服务那条通知的载体，所以
  /// 「有没有通知栏/锁屏控制」由这一项决定；「切后台是否继续出声」另由
  /// [playerAutoPause] 决定。
  var mediaControls = true.obs;

  void setMediaControls(bool e) {
    mediaControls.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kMediaControls, e);
    EventBus.instance.emit(EventBus.kMediaControlsChanged, e);
  }

  var autoFullScreen = false.obs;

  void setAutoFullScreen(bool e) {
    autoFullScreen.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kAutoFullScreen, e);
  }

  // todo: 构造一个settings struct,用于批量生成ui和配置参数
  // 滑动调节亮度/音量上下滑动手势控制
  var verticalDragLock = false.obs;

  void setVerticalDragLock(bool e) {
    verticalDragLock.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kVerticalDragLock, e);
  }

  /// 「键盘控制」总开关。关掉后视频区不再消费任何按键（Tab 导航等默认行为不受影响），
  /// 按钮 Tooltip 上的键帽也一并隐藏（见 `player_tooltip.dart`）。
  var keyboardControl = true.obs;

  void setKeyboardControl(bool e) {
    keyboardControl.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kKeyboardControl, e);
  }

  /// 聚合搜索开关。开启后搜索页一次查询所有支持平台，不再使用平台 Tab。
  var aggregateSearchEnabled = false.obs;

  void loadAggregateSearchEnabled() {
    aggregateSearchEnabled.value = LocalStorageService.instance.getValue(
      LocalStorageService.kAggregateSearchEnabled,
      false,
    );
  }

  void setAggregateSearchEnabled(bool e) {
    aggregateSearchEnabled.value = e;
    LocalStorageService.instance.setValue(
      LocalStorageService.kAggregateSearchEnabled,
      e,
    );
  }

  /// 「自定义键位」开关。关＝所有动作走默认键位、设置页隐藏逐条改键区。
  ///
  /// 关掉时**不动** [shortcutOverrides] 里存的东西：用户的心血留在磁盘上，
  /// 重新打开开关就原样回来。这也是它独立于 [resetAllShortcuts] 的意义——
  /// 「暂时不用自定义」和「忘掉我的自定义」是两件事。
  var shortcutCustom = false.obs;

  void setShortcutCustom(bool e) {
    shortcutCustom.value = e;
    LocalStorageService.instance.setValue(
      LocalStorageService.kPlayerShortcutsCustom,
      e,
    );
  }

  /// 播放器快捷键的**用户覆盖表**（不是生效表——生效表见 [effectiveShortcuts]）。
  ///
  /// 只存用户动过的项，所以「恢复默认」是把键删掉而不是写回默认值。
  /// 每次变更都换成一个**新 map 实例**再写回：`Rx` 的 setter 会在 `_value == val`
  /// 时直接不通知，而 Map 的 `==` 是同一性比较——原地改内容就永远刷不到订阅者，
  /// 设置页与播放器都会停在旧的那份上。
  ///
  /// 用 `Rx<Map<...>>` 而不是 `<...>{}.obs`：后者返回 `RxMap`，它不是 `Rx` 的子类型
  /// （是 `MapMixin + RxObjectMixin`），既接不住整体替换的写法，值类型也没法是可空的。
  final Rx<Map<PlayerShortcut, ShortcutBinding?>> shortcutOverrides = Rx<Map<PlayerShortcut, ShortcutBinding?>>({});

  /// 当前生效的完整键位表（每个动作一项；值为 null 表示该动作被「不设置」禁用）。
  ///
  /// 自定义关闭时喂给 [resolveEffectiveShortcuts] 的是一张空覆盖表，于是每个动作
  /// 都落到默认值——「关掉自定义」不需要逐条写回默认值，也不会污染用户存的覆盖表。
  /// 读它要在 `Obx` 里（会订阅 [shortcutOverrides] 与 [shortcutCustom]）。播放器
  /// 挂件是在按键发生时现读，不建订阅——它不需要「键位变了就重建」，只需要
  /// 「按下的那一刻按最新配置解释」。
  Map<PlayerShortcut, ShortcutBinding?> get effectiveShortcuts => resolveEffectiveShortcuts(
        shortcutCustom.value ? shortcutOverrides.value : const {},
      );

  /// 某个动作此刻的绑定（含「不设置」＝null）。
  ShortcutBinding? bindingFor(PlayerShortcut action) => effectiveShortcuts[action];

  void loadShortcuts() {
    shortcutOverrides.value = decodeShortcuts(
      LocalStorageService.instance.getValue(
        LocalStorageService.kPlayerShortcuts,
        "",
      ),
    );
  }

  void _saveShortcutOverrides() {
    LocalStorageService.instance.setValue(
      LocalStorageService.kPlayerShortcuts,
      encodeShortcuts(shortcutOverrides.value),
    );
  }

  /// 给某个动作设一个绑定（含传 null 表示「不设置」）。
  void setShortcut(PlayerShortcut action, ShortcutBinding? binding) {
    final next = Map<PlayerShortcut, ShortcutBinding?>.of(
      shortcutOverrides.value,
    );
    next[action] = binding;
    shortcutOverrides.value = next;
    _saveShortcutOverrides();
  }

  /// 单个动作恢复默认：删掉覆盖项，而不是写回一份默认值快照。
  void resetShortcut(PlayerShortcut action) {
    if (!shortcutOverrides.value.containsKey(action)) {
      return;
    }
    final next = Map<PlayerShortcut, ShortcutBinding?>.of(
      shortcutOverrides.value,
    )..remove(action);
    shortcutOverrides.value = next;
    _saveShortcutOverrides();
  }

  /// 全部动作恢复默认（设置页右上角那颗 ↺）。
  void resetAllShortcuts() {
    if (shortcutOverrides.value.isEmpty) {
      return;
    }
    shortcutOverrides.value = <PlayerShortcut, ShortcutBinding?>{};
    _saveShortcutOverrides();
  }

  /// 播放器布局只有**一份通用配置**：四槽位全序，四个宿主默认都投影自它。
  ///
  /// null 表示未自定义，各宿主使用默认布局。
  /// 每次变更换一个新实例写回——GetX 的 `==` 是同一性比较，原地改内容不会通知订阅者。
  final Rx<PlayerLayoutOverride?> playerLayoutBase = Rx<PlayerLayoutOverride?>(null);

  /// 显式「为此场景单独设置」过的宿主。键只在用户 fork 时出现，其余宿主共享
  /// [playerLayoutBase]。这里存的是该场景自己的完整布局，不是跟随关系——
  /// 没有链、没有成环，也不再需要一份跨形态的只读态。
  final Rx<Map<PlayerHost, PlayerLayoutOverride>> playerLayoutScenes =
      Rx<Map<PlayerHost, PlayerLayoutOverride>>(<PlayerHost, PlayerLayoutOverride>{});

  PlayerLayoutState get _playerLayoutState => PlayerLayoutState(
        base: playerLayoutBase.value,
        exceptions: playerLayoutScenes.value,
      );

  PlayerLayoutState get playerLayoutSnapshot => _playerLayoutState;

  /// 持久化完成后才更新所有观看中的宿主。失败时保留原设置。
  Future<void> commitPlayerLayout(PlayerLayoutState state) async {
    final normalized = PlayerLayoutState(
      base: state.base == null ? null : _normalizeWrittenLayout(kPlayerLayoutBaseHost, state.base!),
      exceptions: {
        for (final entry in state.exceptions.entries) entry.key: _normalizeWrittenLayout(entry.key, entry.value),
      },
    );
    final encoded = encodePlayerLayoutState(normalized);
    await LocalStorageService.instance.setValue(LocalStorageService.kPlayerLayout, encoded);
    playerLayoutBase.value = normalized.base;
    playerLayoutScenes.value = normalized.exceptions;
  }

  bool get hasCustomPlayerLayout => !_playerLayoutState.isEmpty;

  /// 这个宿主是否脱离了通用布局、单独设置过。
  bool playerLayoutIsScoped(PlayerHost host) => playerLayoutScenes.value.containsKey(host);

  void loadPlayerLayout() {
    final state = decodePlayerLayoutState(
      LocalStorageService.instance.getValue(
        LocalStorageService.kPlayerLayout,
        "",
      ),
    );
    playerLayoutBase.value = state.base;
    playerLayoutScenes.value = state.exceptions;
  }

  void _savePlayerLayout() {
    LocalStorageService.instance.setValue(
      LocalStorageService.kPlayerLayout,
      encodePlayerLayoutState(_playerLayoutState),
    );
  }

  /// 编辑器/默认布局在**当前设备**上的能力。桌面格子不是触屏（没有「静音这一路」），
  /// iOS 没有系统小窗；不区分就会留下「编辑器里能摆、条带上永远不画」的孤儿。
  bool get _layoutIsTouch => !isDesktop;
  bool get _layoutCanSmallWindow => isDesktop || Platform.isAndroid;

  /// 某个宿主此刻生效的布局：场景例外 > 通用布局 > 自己的默认，末尾统一投影到
  /// 这个宿主的拓扑（见 [effectivePlayerLayout]）。设置页与渲染层共用同一份结果。
  PlayerLayoutOverride playerLayoutFor(PlayerHost host) => effectivePlayerLayout(
        host,
        _playerLayoutState,
        isTouch: _layoutIsTouch,
        canSmallWindow: _layoutCanSmallWindow,
      );

  /// 渲染层问句：null＝既没配过通用布局、这个场景也没单独设置，resolver 继续走
  /// 默认的宽度策略。返回非空（哪怕某一簇为空列表）＝用户接管了排布，按槽位原样渲染。
  PlayerLayoutOverride? playerLayoutOverrideFor(PlayerHost host) {
    final state = _playerLayoutState;
    if (state.base == null && !state.isScoped(host)) {
      return null;
    }
    return effectivePlayerLayout(
      host,
      state,
      isTouch: _layoutIsTouch,
      canSmallWindow: _layoutCanSmallWindow,
    );
  }

  /// 某一簇此刻的控制项（设置页展示用）。
  List<PlayerActionId> playerLayoutSlot(
    PlayerHost host,
    PlayerLayoutSlot slot,
  ) =>
      playerLayoutFor(host)[slot] ?? const [];

  /// 整份布局一次写入（可视化编辑器每次拖放后调用）。
  ///
  /// 归一化规则：
  /// * 只保留这个宿主可编辑的槽位（`playerLayoutSlotsFor`），空槽位也保留——
  ///   「全部移除」是一份合法的自定义布局，不能退回默认 resolver；
  /// * 丢弃运行时不可用的动作、首现去重；
  /// * 落点按 `playerLayoutCanPlace` 校验：返回/标题只进左上角，`⋮` 只进右簇，
  ///   普通动作不进左上角。
  ///
  /// 写入目标由作用域决定：场景已单独设置 → 只改它；否则写进**通用布局**，
  /// 共享布局保留其他宿主的专用动作，见 [foldLayoutIntoBase]。
  void setPlayerLayout(PlayerHost host, PlayerLayoutOverride layout) {
    final normalized = _normalizeWrittenLayout(host, layout);
    if (playerLayoutScenes.value.containsKey(host)) {
      playerLayoutScenes.value = {
        ...playerLayoutScenes.value,
        host: normalized,
      };
    } else {
      final currentBase = playerLayoutBase.value ??
          playerLayoutDefaultFor(
            kPlayerLayoutBaseHost,
            isTouch: _layoutIsTouch,
            canSmallWindow: _layoutCanSmallWindow,
          );
      playerLayoutBase.value = foldLayoutIntoBase(
        host,
        normalized,
        currentBase,
        isTouch: _layoutIsTouch,
        canSmallWindow: _layoutCanSmallWindow,
      );
    }
    _savePlayerLayout();
  }

  PlayerLayoutOverride _normalizeWrittenLayout(
    PlayerHost host,
    PlayerLayoutOverride layout,
  ) {
    final available = playerLayoutAvailableFor(
      host,
      isTouch: _layoutIsTouch,
      canSmallWindow: _layoutCanSmallWindow,
    ).toSet();
    final seen = <PlayerActionId>{};
    final normalized = <PlayerLayoutSlot, List<PlayerActionId>>{};
    for (final slot in playerLayoutSlotsFor(host)) {
      final ids = <PlayerActionId>[];
      for (final id in layout[slot] ?? const <PlayerActionId>[]) {
        if (!available.contains(id)) {
          continue;
        }
        // 先判落点再 `seen.add`：错位项被丢掉时不能顺手占住「已出现」，
        // 否则同一个动作在正确槽位里会被误判成重复项。
        if (!playerLayoutCanPlace(host, slot, id)) {
          continue;
        }
        if (!seen.add(id)) {
          continue;
        }
        ids.add(id);
      }
      normalized[slot] = ids;
    }
    return normalized;
  }

  /// 改一簇。基于 [setPlayerLayout] 做归一化，其他槽位原样保留。
  ///
  /// 同一宿主内一个动作只占一个槽位：这次放进 [ids] 的项会从其他槽位摘掉
  /// （「从右上角移到右下角」＝一次 setter 调用，两边同时更新）。
  void setPlayerLayoutSlot(
    PlayerHost host,
    PlayerLayoutSlot slot,
    List<PlayerActionId> ids,
  ) {
    final nextHost = Map<PlayerLayoutSlot, List<PlayerActionId>>.of(
      playerLayoutFor(host),
    );
    // 先摘掉其他槽位里的同名项，再写入目标：`setPlayerLayout` 按槽位顺序去重，
    // 不先摘的话「从左上角搬到右下角」会被靠前的槽位重新抢回去。
    final placed = ids.toSet();
    for (final other in nextHost.keys.toList()) {
      if (other == slot) {
        continue;
      }
      nextHost[other] = [
        for (final id in nextHost[other] ?? const <PlayerActionId>[])
          if (!placed.contains(id)) id,
      ];
    }
    nextHost[slot] = List<PlayerActionId>.of(ids);
    setPlayerLayout(host, nextHost);
  }

  /// 单簇恢复默认（编辑器右上角那颗 ↺）。完全没配过时什么都不用做。
  void resetPlayerLayoutSlot(PlayerHost host, PlayerLayoutSlot slot) {
    if (!hasCustomPlayerLayout) {
      return;
    }
    setPlayerLayoutSlot(
      host,
      slot,
      playerLayoutDefaultFor(
            host,
            isTouch: _layoutIsTouch,
            canSmallWindow: _layoutCanSmallWindow,
          )[slot] ??
          const [],
    );
  }

  /// 恢复当前作用域的默认：
  /// * 场景已单独设置 → 删掉它的例外，回到通用布局；
  /// * 通用布局 → 清掉它，四个场景一起回到各自的默认。
  void resetPlayerLayout(PlayerHost host) {
    if (playerLayoutScenes.value.containsKey(host)) {
      playerLayoutScenes.value = Map<PlayerHost, PlayerLayoutOverride>.of(
        playerLayoutScenes.value,
      )..remove(host);
      _savePlayerLayout();
      return;
    }
    if (playerLayoutBase.value == null) {
      return;
    }
    playerLayoutBase.value = null;
    _savePlayerLayout();
  }

  /// 切换作用域：true＝把此刻生效的布局 fork 成「只此场景」，false＝删掉例外、
  /// 回到通用布局。返回是否真的改了。
  ///
  /// fork 以当前生效布局为起点，所以开启单独设置那一刻画面不会跳变。
  bool setPlayerLayoutScope(PlayerHost host, {required bool scoped}) {
    final scenes = playerLayoutScenes.value;
    if (scoped) {
      if (scenes.containsKey(host)) {
        return false;
      }
      playerLayoutScenes.value = {
        ...scenes,
        host: playerLayoutFor(host),
      };
    } else {
      if (!scenes.containsKey(host)) {
        return false;
      }
      playerLayoutScenes.value = Map<PlayerHost, PlayerLayoutOverride>.of(scenes)..remove(host);
    }
    _savePlayerLayout();
    return true;
  }

  /// 全部恢复默认（设置页右上角那颗 ↺）：通用布局与所有场景例外一起清空。
  void resetAllPlayerLayouts() {
    if (!hasCustomPlayerLayout) {
      return;
    }
    playerLayoutBase.value = null;
    playerLayoutScenes.value = <PlayerHost, PlayerLayoutOverride>{};
    _savePlayerLayout();
  }

  RxSet<String> shieldList = <String>{}.obs;

  void addShieldList(String e) {
    shieldList.add(e);
    LocalStorageService.instance.shieldBox.put(e, e);
  }

  void removeShieldList(String e) {
    shieldList.remove(e);
    LocalStorageService.instance.shieldBox.delete(e);
  }

  Future clearShieldList() async {
    shieldList.clear();
    await LocalStorageService.instance.shieldBox.clear();
  }

  void setScaleMode(int value) {
    scaleMode.value = value;
    LocalStorageService.instance.setValue(
      LocalStorageService.kPlayerScaleMode,
      value,
    );
  }

  void setAspectByUser(double value) {
    aspectByUser.value = value;
    LocalStorageService.instance.setValue(
      LocalStorageService.kPlayerAspectByUser,
      value,
    );
  }

  void setAspectWidth(int value) {
    aspectWidth.value = value;
    LocalStorageService.instance.setValue(
      LocalStorageService.kPlayerAspectWidth,
      value,
    );
  }

  void setAspectHeight(int value) {
    aspectHeight.value = value;
    LocalStorageService.instance.setValue(
      LocalStorageService.kPlayerAspectHeight,
      value,
    );
  }

  RxList<String> siteSort = RxList<String>();

  void setSiteSort(List<String> e) {
    siteSort.value = e;
    LocalStorageService.instance.setValue(
      LocalStorageService.kSiteSort,
      siteSort.join(","),
    );
  }

  RxList<String> homeSort = RxList<String>();

  void setHomeSort(List<String> e) {
    homeSort.value = e;
    LocalStorageService.instance.setValue(
      LocalStorageService.kHomeSort,
      homeSort.join(","),
    );
  }

  Rx<double> playerVolume = 100.0.obs;

  /// 静音前的总音量（内存态、不落盘）。
  ///
  /// 静音就是「把总音量写 0」，取消静音时从这里还原——不再另设一份静音状态，
  /// 也不用第二套音量权威表达它。跟随每一次非零写入更新，所以「先把滑条拖到 0
  /// 再点音量颗」也能还原到拖到 0 之前的音量；静音后拖滑条本身就是一次音量写入，
  /// 拖回 >0 即自然解除静音。
  double _volumeBeforeMute = 100.0;

  /// 取消静音时还原到的总音量。
  ///
  /// 从没写过非零值（或读到旧数据为 0）时退回上限，保证点一下一定听得见；
  /// 并夹进当前上限：上限调低后旧记忆里可能留着更大的值，而 mpv 对越界 volume
  /// 是拒绝写入而不是夹紧，还原值必须自己先夹好。
  double get volumeBeforeMute {
    final max = playerMaxVolume.value.toDouble();
    final restore = _volumeBeforeMute > 0.001 ? _volumeBeforeMute : max;
    return restore.clamp(0.0, max);
  }

  /// 取消静音：把总音量还原到静音前的值。
  ///
  /// 记忆值本身也可能落在静音侧（拖动最后一步可能停在 0.0x%，与 `muted` 的
  /// 比值阈值同一口径）：直接还原它，图标与听感上都还是静音，点一下就像没反应。
  /// 点图标是明确的「把声音还给我」，这时退回上限，保证一定听得见。
  void restorePlayerVolumeFromMute() {
    setPlayerVolume(volumeBeforeMute);
    if (playerVolume.value <= playerMaxVolume.value * 0.001) {
      setPlayerVolume(playerMaxVolume.value.toDouble());
    }
  }

  void setPlayerVolume(double value) {
    playerVolume.value = value;
    if (value > 0.001) {
      _volumeBeforeMute = value;
    }
    LocalStorageService.instance.setValue(
      LocalStorageService.kPlayerVolume,
      value,
    );
  }

  /// 播放器最大音量（mpv volume-max）。100 为不放大，130 是 mpv 官方默认上限。
  Rx<int> playerMaxVolume = 100.obs;

  void setPlayerMaxVolume(int e) {
    playerMaxVolume.value = e;
    LocalStorageService.instance.setValue(
      LocalStorageService.kPlayerMaxVolume,
      e,
    );
    // 上限调低时把当前音量一并夹到上限内，避免滑块位置越界
    // （音量本身由 mpv 按 volume-max 截断，不必另行下发）
    if (playerVolume.value > e) {
      setPlayerVolume(e.toDouble());
    }
    // 通知当前播放器重设 volume-max，不必重进直播间
    EventBus.instance.emit(EventBus.kPlayerMaxVolumeChanged, e);
  }

  /// 多开播放：非聚焦格的音量比例，乘在总音量上。
  ///
  /// 默认 0.3（≈ −10.5 dB）：开压低时是「聚焦格正常、其余压低」而不是静音，所以刻意不取 0。
  /// 允许 0 但那是用户自己的选择，滑块到 0 附近是渐弱而非突变。
  var multiPlayDuckVolume = 0.3.obs;

  void setMultiPlayDuckVolume(double e) {
    multiPlayDuckVolume.value = e;
    LocalStorageService.instance.setValue(
      LocalStorageService.kMultiPlayDuckVolume,
      e,
    );
  }

  /// 多开播放：非聚焦格是否自动压低。
  ///
  /// 默认关：主模型是「每一路自己说了算」，压低只是给习惯「聚焦即安静」的人的可选行为。
  /// 关掉时 [multiPlayDuckVolume] 原样留着，重新打开不用再调一遍。
  var multiPlayDuckEnabled = false.obs;

  void setMultiPlayDuckEnabled(bool e) {
    multiPlayDuckEnabled.value = e;
    LocalStorageService.instance.setValue(
      LocalStorageService.kMultiPlayDuckEnable,
      e,
    );
  }

  /// 多开播放：副格的 mpv 缓存上限（MiB）。
  ///
  /// media_kit 默认每路 32MiB，四路就是 128MiB 起；这是弱机上的主要内存旋钮。
  var multiPlayTileBufferSize = 16.obs;

  void setMultiPlayTileBufferSize(int e) {
    multiPlayTileBufferSize.value = e;
    LocalStorageService.instance.setValue(
      LocalStorageService.kMultiPlayTileBufferSize,
      e,
    );
  }

  /// 多开播放：是否显示各格的弹幕。关闭后各路弹幕的 item 集合保持为空。
  var multiPlayTileDanmaku = true.obs;

  void setMultiPlayTileDanmaku(bool e) {
    multiPlayTileDanmaku.value = e;
    LocalStorageService.instance.setValue(
      LocalStorageService.kMultiPlayTileDanmaku,
      e,
    );
  }

  /// 多开播放：批量入口默认预载几路（2~4）。
  ///
  /// 只影响「关注页勾选后批量多开」的入口；手动一路路加（[MultiPlaySession.addRoom]）
  /// 上限仍是 [kMultiPlayMaxTiles]，不受这个值约束。
  var multiPlayDefaultTiles = 4.obs;

  void setMultiPlayDefaultTiles(int e) {
    final clamped = e.clamp(kMultiPlayMinTiles, kMultiPlayMaxTiles);
    multiPlayDefaultTiles.value = clamped;
    LocalStorageService.instance.setValue(
      LocalStorageService.kMultiPlayDefaultTiles,
      clamped,
    );
  }

  var pipHideDanmu = true.obs;

  void setPIPHideDanmu(bool e) {
    pipHideDanmu.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kPIPHideDanmu, e);
  }

  /// 小窗锁定画面纵横比（默认开启）
  var pipLockAspect = true.obs;

  void setPipLockAspect(bool e) {
    pipLockAspect.value = e;
    LocalStorageService.instance.setValue(
      LocalStorageService.kPipLockAspect,
      e,
    );
  }

  /// window Setting
  // 开屏自动最大化
  var windowMaxAuto = false.obs;
  void setWindowMaxAuto(bool e) {
    windowMaxAuto.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kWindowMaxAuto, e);
  }

  var windowMaxState = false.obs;
  void setWindowMaxState(bool e) {
    windowMaxState.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kWindowMaxState, e);
  }

  /// window小窗size
  var windowPipX = 0.0.obs;

  void setWindowPipX(double e) {
    windowPipX.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kWindowPipX, e);
  }

  var windowPipY = 0.0.obs;

  void setWindowPipY(double e) {
    windowPipY.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kWindowPipY, e);
  }

  var windowPipWidth = 320.0.obs;

  void setWindowPipWidth(double e) {
    windowPipWidth.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kWindowPipWidth, e);
  }

  var windowPipHeight = 180.0.obs;

  void setWindowPipHeight(double e) {
    windowPipHeight.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kWindowPipHeight, e);
  }

  var danmuTopMargin = 0.0.obs;

  void setDanmuTopMargin(double e) {
    danmuTopMargin.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDanmuTopMargin, e);
  }

  var danmuBottomMargin = 0.0.obs;

  void setDanmuBottomMargin(double e) {
    danmuBottomMargin.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDanmuBottomMargin, e);
  }

  /// 弹幕去重参数设置
  var danmuTextNormalization = true.obs;

  void setDanmuTextNormalization(bool e) {
    danmuTextNormalization.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDanmuTextNormalization, e);
  }

  var danmuMaxFrequency = 3.obs;

  void setDanmuMaxFrequency(int e) {
    danmuMaxFrequency.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDanmuMaxFrequency, e);
  }

  var danmuFrequencyControl = true.obs;

  void setDanmuFrequencyControl(bool e) {
    danmuFrequencyControl.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDanmuFrequencyControl, e);
  }

  var danmuWindowMs = 15.obs;

  void setDanmuWindowMs(int e) {
    danmuWindowMs.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDanmuWindowMs, e);
  }

  var bilibiliLoginTip = true.obs;

  void setBiliBiliLoginTip(bool e) {
    bilibiliLoginTip.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kBilibiliLoginTip, e);
  }

  var logEnable = false.obs;

  void setLogEnable(bool e) {
    logEnable.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kLogEnable, e);
  }

  var firebaseEnable = false.obs;

  void setFirebaseEnable(bool e) {
    firebaseEnable.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kFirebaseEnable, e);
  }

  var customPlayerOutput = false.obs;

  void setCustomPlayerOutput(bool e) {
    customPlayerOutput.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kCustomPlayerOutput, e);
  }

  var videoOutputDriver = "".obs;

  void setVideoOutputDriver(String e) {
    videoOutputDriver.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kVideoOutputDriver, e);
  }

  var audioOutputDriver = "".obs;

  void setAudioOutputDriver(String e) {
    audioOutputDriver.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kAudioOutputDriver, e);
  }

  var videoHardwareDecoder = "".obs;

  void setVideoHardwareDecoder(String e) {
    videoHardwareDecoder.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kVideoHardwareDecoder, e);
  }

  var videoDoubleBuffering = false.obs;

  void setVideoDoubleBuffering(bool e) {
    videoDoubleBuffering.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kVideoDoubleBuffering, e);
  }

  var enableRtxVsr = false.obs;

  void setEnableRtxVsr(bool e) {
    enableRtxVsr.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kEnableRtxVsr, e);
  }

  /// 音量均衡开关；开启时固定使用 -14 LUFS。
  var volumeNormalize = true.obs;

  void setVolumeNormalize(bool e) {
    volumeNormalize.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kVolumeNormalize, e);
    EventBus.instance.emit(EventBus.kVolumeNormalizeChanged, e);
  }

  /// Stats 覆盖层后端："app" = Flutter 自绘浮层（默认，HDR 屏不会出现 mpv OSD 的亮度闪烁），
  /// "mpv" = mpv 内置 stats.lua（script-binding，需内核编入 Lua）。
  var osdBackend = "app".obs;

  void setOSDBackend(String e) {
    osdBackend.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kOSDBackend, e);
    // 通知当前播放器收尾：切到 mpv 时关掉自绘浮层，切回自绘时关掉 mpv 的 OSD。
    EventBus.instance.emit(EventBus.kOSDBackendChanged, e);
  }

  var autoUpdateFollowEnable = false.obs;

  void setAutoUpdateFollowEnable(bool e) {
    autoUpdateFollowEnable.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kAutoUpdateFollowEnable, e);
  }

  var autoUpdateFollowDuration = 10.obs;

  void setAutoUpdateFollowDuration(int e) {
    autoUpdateFollowDuration.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kUpdateFollowDuration, e);
  }

  var updateFollowThreadCount = 4.obs;

  void setUpdateFollowThreadCount(int e) {
    updateFollowThreadCount.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kUpdateFollowThreadCount, e);
  }

  var followSnapshotEnable = false.obs;

  void setFollowSnapshotEnable(bool e) {
    followSnapshotEnable.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kFollowSnapshotEnable, e);
  }

  var dormancyThreshold = 0.obs;

  void setDormancyThreshold(int e) {
    dormancyThreshold.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDormancyThreshold, e);
  }

  var playerForceHttps = false.obs;

  void setPlayerForceHttps(bool e) {
    playerForceHttps.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kPlayerForceHttps, e);
  }

  var douyinHlsFirst = false.obs;

  void setDouyinHlsFirst(bool e) {
    douyinHlsFirst.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kDouyinHlsFirst, e);
  }

  var cdnStartupOptimize = false.obs;

  void setCdnStartupOptimize(bool e) {
    cdnStartupOptimize.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kCdnStartupOptimize, e);
  }

  var cdnStallAutoOptimize = false.obs;

  void setCdnStallAutoOptimize(bool e) {
    cdnStallAutoOptimize.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kCdnStallAutoOptimize, e);
  }

  var followSortMethod = SortMethod.watchDuration.obs;

  void setFollowSortMethod(SortMethod e) {
    followSortMethod.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kFollowSortMethod, e.storeValue);
  }

  // 关注样式是否紧凑行（「全部」视图选中分组时读取：true = 紧凑行、false = 卡片网格）
  var followStyleNotGrid = true.obs;

  void setFollowStyleNotGrid(bool e) {
    followStyleNotGrid.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kFollowStyleNotGrid, e);
  }

  /// 关注页第二栏是否按平台分类（平台标签取代一次性「智能分组」）。
  ///
  /// 关闭时第二栏只有 3 个内置视图 + 自定义分组；开启后按
  /// [followSiteGroupSites] 显示平台标签（动态筛选，不写 Hive 分组）。
  var followGroupBySite = false.obs;

  void setFollowGroupBySite(bool e) {
    followGroupBySite.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kFollowGroupBySite, e);
  }

  /// 按平台分类时单独显示的平台 id 集合。
  ///
  /// 存量键缺失 = 全部平台打开（与 `siteSort` 缺项补全同口径）；
  /// 换设备恢复 / 版本新增站点后由 [initFollowSiteGroupSites] 补全。
  var followSiteGroupSites = RxList<String>();

  void setFollowSiteGroupSites(List<String> e) {
    followSiteGroupSites.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kFollowSiteGroupSites, e.join(","));
  }

  /// 读入平台子开关：键缺失 = 全部平台（序随 siteSort）。
  ///
  /// **存过值就按用户的选择来，不再补全** —— 「禁用过」与「没禁过」必须分得清：
  /// 照 `initSiteSort` 那样按长度补全，会让用户关掉的平台在下一次开机后复活。
  /// 代价是版本新增平台时，禁过平台的用户看不到新平台；可接受（他本就在裁剪列表）。
  void initFollowSiteGroupSites() {
    final stored = LocalStorageService.instance.getValue(LocalStorageService.kFollowSiteGroupSites, "");
    if (stored.isEmpty) {
      followSiteGroupSites.value = siteSort.toList();
      return;
    }
    followSiteGroupSites.value = stored.split(",").where((s) => s.isNotEmpty).toList();
  }

  // 隐藏不在线的关注
  var hideOfflineFollow = false.obs;

  void setHideOfflineFollow(bool e) {
    hideOfflineFollow.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kHideOfflineFollow, e);
  }

  // 隐藏快速取关按钮。初值与 [initData] 里的读取默认值必须一致（都是 false = 显示）。
  var hideRemoveFollowButton = false.obs;

  void setHideRemoveFollowButton(bool e) {
    hideRemoveFollowButton.value = e;
    LocalStorageService.instance.setValue(LocalStorageService.kHideRemoveFollow, e);
  }

  /// 保存关注列表快照
  FollowSnapshot? followSnapshot;

  Future setFollowSnapshot(FollowSnapshot followSnapshot) {
    return LocalStorageService.instance.setValue(LocalStorageService.kFollowSnapshot, followSnapshot);
  }
}
