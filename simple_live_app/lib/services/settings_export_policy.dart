import 'package:simple_live_app/services/local_storage_service.dart';

/// 配置导出、导入与 WebDAV 设置同步共用的显式白名单策略。
///
/// 采用白名单而非黑名单，确保 Cookie、WebDAV 凭据、设备本机状态、遥测开关等
/// 不会因新增字段或历史残留键而意外泄露到导出文件/云端，也不会被远端备份篡改。
class SettingsExportPolicy {
  SettingsExportPolicy._();

  static const Set<String> allowlist = {
    // 画面 / 布局 / 主题 / 导航
    LocalStorageService.kPlayerScaleMode,
    LocalStorageService.kPlayerAspectByUser,
    LocalStorageService.kPlayerAspectWidth,
    LocalStorageService.kPlayerAspectHeight,
    LocalStorageService.kSiteSort,
    LocalStorageService.kHomeSort,
    LocalStorageService.kNavBarStyle,
    LocalStorageService.kHideTopBar,
    LocalStorageService.kHideBottomBar,
    LocalStorageService.kBarHideType,
    LocalStorageService.kThemeMode,
    LocalStorageService.kStyleColor,
    LocalStorageService.kIsDynamic,
    LocalStorageService.kColorStyle,
    LocalStorageService.kCustomFont,
    LocalStorageService.kBilibiliLoginTip,
    // 弹幕
    LocalStorageService.kDanmuSize,
    LocalStorageService.kDanmuSpeed,
    LocalStorageService.kDanmuArea,
    LocalStorageService.kDanmuOpacity,
    LocalStorageService.kDanmuStrokeWidth,
    LocalStorageService.kDanmuHideScroll,
    LocalStorageService.kDanmuHideBottom,
    LocalStorageService.kDanmuHideTop,
    LocalStorageService.kDanmuTopMargin,
    LocalStorageService.kDanmuBottomMargin,
    LocalStorageService.kDanmuEnable,
    LocalStorageService.kDanmakuMaskEnable,
    LocalStorageService.kDanmakuMergeEnable,
    LocalStorageService.kDanmuEmoticonEnable,
    LocalStorageService.kDanmuFormatColorEnable,
    LocalStorageService.kDanmuFontWeight,
    LocalStorageService.kDanmakuFontClamped,
    LocalStorageService.kDanmakuFontClampUpSens,
    LocalStorageService.kDanmakuFontClampDownSens,
    LocalStorageService.kDanmuTextNormalization,
    LocalStorageService.kDanmuWindowMs,
    LocalStorageService.kDanmuFrequencyControl,
    LocalStorageService.kDanmuMaxFrequency,
    // 播放器 / 聊天栏 / 多开 / 快捷键
    LocalStorageService.kHardwareDecode,
    LocalStorageService.kChatTextSize,
    LocalStorageService.kChatTextGap,
    LocalStorageService.kChatTranslateEnabled,
    LocalStorageService.kChatTranslateScope,
    LocalStorageService.kChatTranslateTargetLang,
    LocalStorageService.kChatTranslateDisplayMode,
    LocalStorageService.kChatTranslateModel,
    LocalStorageService.kLiveRoomSidebarWidth,
    LocalStorageService.kQualityLevel,
    LocalStorageService.kQualityLevelCellular,
    LocalStorageService.kAutoExitEnable,
    LocalStorageService.kAutoExitDuration,
    LocalStorageService.kRoomAutoExitDuration,
    LocalStorageService.kPlayerCompatMode,
    LocalStorageService.kPlayerAutoPause,
    LocalStorageService.kMediaControls,
    LocalStorageService.kPlayerBufferSize,
    LocalStorageService.kPlayerForceHttps,
    LocalStorageService.kDouyinHlsFirst,
    LocalStorageService.kCdnStartupOptimize,
    LocalStorageService.kCdnStallAutoOptimize,
    LocalStorageService.kAutoFullScreen,
    LocalStorageService.kPlayerVolume,
    LocalStorageService.kPlayerMaxVolume,
    LocalStorageService.kMultiPlayDefaultTiles,
    LocalStorageService.kMultiPlayDuckVolume,
    LocalStorageService.kMultiPlayDuckEnable,
    LocalStorageService.kMultiPlayTileBufferSize,
    LocalStorageService.kMultiPlayTileDanmaku,
    LocalStorageService.kVerticalDragLock,
    LocalStorageService.kKeyboardControl,
    LocalStorageService.kPlayerShortcuts,
    LocalStorageService.kPlayerShortcutsCustom,
    LocalStorageService.kPlayerLayout,
    LocalStorageService.kPIPHideDanmu,
    LocalStorageService.kPipLockAspect,
    LocalStorageService.kCustomPlayerOutput,
    LocalStorageService.kVideoOutputDriver,
    LocalStorageService.kVideoHardwareDecoder,
    LocalStorageService.kAudioOutputDriver,
    LocalStorageService.kVideoDoubleBuffering,
    LocalStorageService.kTimeShiftEnabled,
    LocalStorageService.kTimeShiftSeconds,
    LocalStorageService.kTimeShiftMiB,
    LocalStorageService.kEnableRtxVsr,
    LocalStorageService.kVolumeNormalize,
    LocalStorageService.kOSDBackend,
    // 关注 / 窗口 / 搜索 / 虎牙公开 UA
    LocalStorageService.kAutoUpdateFollowEnable,
    LocalStorageService.kUpdateFollowDuration,
    LocalStorageService.kUpdateFollowThreadCount,
    LocalStorageService.kWindowMaxAuto,
    LocalStorageService.kWindowMaxState,
    LocalStorageService.kWindowX,
    LocalStorageService.kWindowY,
    LocalStorageService.kWindowWidth,
    LocalStorageService.kWindowHeight,
    LocalStorageService.kWindowPipX,
    LocalStorageService.kWindowPipY,
    LocalStorageService.kWindowPipWidth,
    LocalStorageService.kWindowPipHeight,
    LocalStorageService.kFollowSortMethod,
    LocalStorageService.kFollowStyleNotGrid,
    LocalStorageService.kFollowGroupBySite,
    LocalStorageService.kFollowSiteGroupSites,
    LocalStorageService.kHideOfflineFollow,
    LocalStorageService.kHideRemoveFollow,
    LocalStorageService.kFollowSnapshotEnable,
    LocalStorageService.kDormancyThreshold,
    LocalStorageService.kAggregateSearchEnabled,
    LocalStorageService.kHuyaSdkUa,
  };

  static bool isAllowedKey(dynamic key) => key is String && allowlist.contains(key);

  static Map<String, dynamic> filterForExport(Map<dynamic, dynamic> raw) {
    final result = <String, dynamic>{};
    raw.forEach((key, value) {
      if (isAllowedKey(key)) {
        result[key as String] = value;
      }
    });
    return result;
  }

  static Map<String, dynamic> filterForImport(Map<dynamic, dynamic> raw) {
    final result = <String, dynamic>{};
    raw.forEach((key, value) {
      if (isAllowedKey(key) && _isPrimitiveOrJsonValue(value)) {
        result[key as String] = value;
      }
    });
    return result;
  }

  static bool _isPrimitiveOrJsonValue(dynamic value) {
    if (value == null || value is bool || value is num || value is String) {
      return true;
    }
    if (value is List) {
      return value.every(_isPrimitiveOrJsonValue);
    }
    if (value is Map) {
      return value.entries.every((e) => e.key is String && _isPrimitiveOrJsonValue(e.value));
    }
    return false;
  }
}
