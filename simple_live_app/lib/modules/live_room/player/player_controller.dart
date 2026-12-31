import 'dart:async';
import 'dart:io';

import 'package:auto_orientation_v2/auto_orientation_v2.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:floating/floating.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:flutter_image_gallery_saver/flutter_image_gallery_saver.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:simple_live_app/app/event_bus.dart';
import 'package:simple_live_app/app/system_ui_inset.dart';
import 'package:simple_live_app/services/window_service.dart';
import 'package:simple_live_app/models/layout/pip_aspect.dart';
import 'package:volume_controller/volume_controller.dart';
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/controller/base_controller.dart';
import 'package:simple_live_app/app/custom_throttle.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/models/layout/live_room_panel_layout.dart';
import 'package:simple_live_app/modules/live_room/player/danmaku_emoticon.dart';
import 'package:simple_live_app/modules/live_room/player/live_time_shift.dart';
import 'package:simple_live_app/modules/live_room/player/playback_error_policy.dart';
import 'package:simple_live_app/modules/live_room/player/playback_starvation_detector.dart';
import 'package:simple_live_app/modules/live_room/player/player_fit.dart';
import 'package:simple_live_app/widgets/settings/settings_switch.dart';
import 'package:livecore/livecore.dart';
import 'package:window_manager/window_manager.dart';

/// 音量均衡（loudnorm / EBU R128 响度标准化）的 mpv 音频滤波链。
///
/// 直播流没有内嵌 ReplayGain 元数据，mpv 的 `--replaygain=track` 对直播是空操作
/// （它只认文件标签）。曾用 dynaudnorm，但它是**峰值**归一化：抖音等平台的转码
/// 普遍挂限幅器，各主播流的峰值都贴着 0dBFS，目标 0.95 算出的增益趋近 1，
/// 等于没效果；听感上的响度差异来自综合响度（LUFS），所以改用 loudnorm：
/// - I=-14       目标综合响度
/// - TP=-1.5     真峰值上限 -1.5 dBTP，防止增益后削波
/// - LRA=11      响度范围 11 LU（默认值），限制压动态的程度
///
/// 注意：loudnorm 动态模式约 3s 一个测量窗，刚进直播间响度要一两个窗才稳定；
/// 内部按 192kHz 处理并强制输出该采样率，mpv 会在链尾自动插 aresample 回设备
/// 采样率，无需手动补偿。
///
/// 依赖播放内核编入 loudnorm 滤镜；若内核不支持，运行时通过日志自愈自动降级避免静音。
String volumeNormalizeAF() => 'lavfi=[loudnorm=I=-14:TP=-1.5:LRA=11]';

/// 本次会话已探测到播放内核缺少音频滤镜。
/// 滤镜有无是编译期属性，会话内不会变；置位后不再挂载，避免每次进直播间都静音一次。
bool _volumeNormalizeUnsupported = false;

/// 音量均衡滤波链已挂载、正在等起播结果（用于匹配失败日志，避免误伤其他日志）。
bool _volumeNormalizePending = false;

/// 本次会话的播放内核是否编入了 Lua（决定 mpv 内置 OSD 是否可用）。
/// Lua 有无是编译期属性，会话内不会变；首次探测后缓存。
bool? _mpvLuaSupported;

/// `initializePlayer()` 里通过 `setProperty` 设置的配置项，用于回读校验。
///
/// media_kit 的 `NativePlayer.setProperty()` 直接调用 `mpv_set_property_string()`
/// 并**丢弃返回值**（见 media_kit `real.dart`），因此属性名写错、值非法或平台不支持时
/// 既不抛异常也不打日志，只能通过 `getProperty` 回读来确认「设置到底有没有生效」。
///
/// 这里只放「设置类」属性。运行时诊断属性（cache-buffering-state、paused-for-cache、
/// frame-drop-count 等）不在此列：它们只在起播后才有值，播放期间请直接看 OSD 浮层的
/// Cache / Frame 页。
const List<String> _kPlayerConfigProps = [
  // 本项目通过 setProperty 设置的配置项
  'ao',
  'volume-max',
  'vf',
  'af',
  'hwdec',
  'force-seekable',
  'tls-verify',
  'tls-ca-file',
  'ytdl',
  'osd-fonts-dir',
  'osd-font',
  'sub-fonts-dir',
  'sub-font',
  'cache',
  'cache-secs',
  'cache-on-disk',
  'demuxer-max-back-bytes',
  'demuxer-seekable-cache',
  'demuxer-donate-buffer',
  'demuxer-cache-dir',
  // 不由本项目设置，但决定实际延迟 / 内存上限，一并回读便于对照
  'demuxer-readahead-secs',
  'demuxer-max-bytes',
  'hr-seek',
];

/// 直播缓存策略：本场景要下发给 mpv 的**完整属性表**（键 → 值，插入顺序即写入顺序）。
///
/// 抽成纯函数是为了可测：`test/player_cache_policy_test.dart` 直接钉住这张表的
/// 最终键值，覆盖时移策略和原有的桌面、Android 双重缓冲策略。
/// [initializePlayer] 只负责按序 `setProperty`，**别再在别处补写这些键**——
/// 绕过本函数的写入不会被测试覆盖。
///
/// 根据：https://mpv.io/manual/stable/#cache
/// - `cache=<yes|no|auto>`：前向预读开关。设 no 省不了多少内存，却会让预读退回
///   `--demuxer-readahead-secs`（约 1s），且 mpv 不再上报 cache-buffering-state /
///   paused-for-cache，网络抖动时只能硬卡。
/// - `cache-secs=<seconds>`：预读上限。基础值由
///   `PlayerMixin.resolvePlayerCacheSecs` 按站点解析后以 [cacheSecs] 传入。
/// - `demuxer-max-back-bytes`：回退缓存，直播不 seek → 0 省内存；双重缓冲再复位。
/// - 未开启时移时，内存上限由 media_kit 的 `PlayerConfiguration.bufferSize` 写入
///   `demuxer-max-bytes` 封顶，不在本表内。
///
/// 平台差异是刻意的（Android 的 force-seekable 属同一组 temporary fix）：
/// **Android 且关闭时移和双重缓冲时整表为空**，一个键都不写——那是改前既有行为，
/// cache-secs 留在 mpv 默认值上；在这里"顺手补写"会静默改变手机端的实际延迟。
Map<String, String> buildLiveCacheProperties({
  required bool isAndroid,
  required bool doubleBuffering,
  required int cacheSecs,
  TimeShiftOptions? timeShift,
}) {
  if (timeShift != null) {
    // 回退后，刚看过的包会变成前向数据。保留 1 MiB 后向额度以启用共享，
    // 其余预算按需在预读和历史之间移动。预读上限不充当起播等待阈值。
    const mib = 1024 * 1024;
    return {
      'cache': 'yes',
      'cache-on-disk': 'no',
      'demuxer-seekable-cache': 'yes',
      'demuxer-donate-buffer': 'yes',
      'demuxer-max-bytes': (((timeShift.budgetMiB - 1).clamp(1, 1024)) * mib).toString(),
      'demuxer-max-back-bytes': mib.toString(),
      'cache-secs': (timeShift.seconds + cacheSecs).toString(),
    };
  }
  final props = <String, String>{};
  if (!isAndroid) {
    props['cache'] = 'yes';
    // media_kit 默认 cache-on-disk=yes，会把流缓存写到磁盘，直播没必要。
    props['cache-on-disk'] = 'no';
    // 直播不往回看 → 不要回退缓存
    props['demuxer-max-back-bytes'] = '0';
    props['demuxer-seekable-cache'] = 'no';
  }
  // 前向预读秒数只写一次。条件与历史行为一致：Android 关双重缓冲时不写。
  if (!isAndroid || doubleBuffering) {
    props['cache-secs'] = cacheSecs.toString();
  }
  // 双重缓冲：加大前向预读 + 保留回退缓存（抗抖动 + 允许小幅回看）。
  //
  // 注意 `demuxer-max-back-bytes` 缓存的是**已播放**的数据，作用只是允许往回 seek，
  // 本身不会让画面更流畅；抗抖动靠的是上面的 `cache-secs`。
  if (doubleBuffering) {
    props['cache'] = 'yes';
    // 上一段已把回退缓存压到 0，这里必须复位，否则「双重缓冲」名不副实。
    // Map 同键后写覆盖先写，与逐条 setProperty 的先后顺序语义一致。
    props['demuxer-max-back-bytes'] = '16777216';
    props['demuxer-seekable-cache'] = 'yes';
    props['demuxer-donate-buffer'] = 'yes';
    // 不设 demuxer-cache-dir：该选项仅对 cache-on-disk 生效，当前禁用磁盘缓存以避免直播无限增长。
    // 缓存上限由 media_kit 的 bufferSize 写入 demuxer-max-bytes 封顶。
  }
  return props;
}

/// Android 端 B 站直播直链所需的 mpv 属性表（键 → 值，插入顺序即写入顺序）。
///
/// 抽成纯函数与 [buildLiveCacheProperties] 同构，便于单测在宿主机上钉住开启、
/// 信任根读取失败回退、以及离开 B 站后的恢复路径。
/// 未进入过 B 站且本次非 B 站时返回空表，避免改动其他站点的 mpv 默认值。
Map<String, String> buildAndroidBilibiliProperties({
  required bool enabled,
  required bool previouslyConfigured,
  String? caFile,
}) {
  if (!enabled && !previouslyConfigured) {
    return const {};
  }
  return {
    'tls-ca-file': enabled ? (caFile ?? '') : '',
    'tls-verify': 'yes',
    // 传入的是已经解析好的 CDN 直链，失败时无需再启动 yt-dlp 子进程。
    'ytdl': enabled ? 'no' : 'yes',
  };
}

/// 构造播放器 `http-proxy` 属性表（纯函数，便于单测验证清除与回环直连行为）。
///
/// 当 [proxyUrl] 为空时显式写入空串 `""`，避免复用的 `mpv` 实例残留上一房间或旧配置。
Map<String, String> buildPlayerProxyProperties({required String? proxyUrl}) {
  final trimmed = proxyUrl?.trim() ?? '';
  return {'http-proxy': trimmed};
}

mixin PlayerMixin {
  TimeShiftOptions? get timeShiftOptions => null;
  TimeShiftOptions? appliedTimeShift;
  final _beforeTimeShift = <String, String>{};

  Future<void> applyLiveCache() async {
    final generation = _initializeGeneration;
    if (player.platform is! NativePlayer) return;
    final pp = player.platform as NativePlayer;
    final doubleBuffering = AppSettingsController.instance.videoDoubleBuffering.value;
    final options = timeShiftOptions;
    final props = buildLiveCacheProperties(
      isAndroid: Platform.isAndroid,
      doubleBuffering: doubleBuffering,
      cacheSecs: resolvePlayerCacheSecs(doubleBuffering),
      timeShift: options,
    );
    // 换房会沿用同一个 mpv。关闭时移时还原原值（含空串默认值），尤其是 Android 默认不写的键。
    if (options != null) {
      for (final key in props.keys) {
        if (_beforeTimeShift.containsKey(key)) continue;
        final previous = await pp.getProperty(key);
        if (generation != _initializeGeneration || pp.disposed) return;
        _beforeTimeShift[key] = previous;
      }
    }
    final values = options == null ? {..._beforeTimeShift, ...props} : props;
    for (final entry in values.entries) {
      if (generation != _initializeGeneration || pp.disposed) return;
      await pp.setProperty(entry.key, entry.value);
    }
    if (generation != _initializeGeneration || pp.disposed) return;
    if (options == null) _beforeTimeShift.clear();
    appliedTimeShift = options;
  }

  GlobalKey<VideoState> globalPlayerKey = GlobalKey<VideoState>();
  GlobalKey globalDanmuKey = GlobalKey();

  /// 播放器实例
  late final player = Player(
    configuration: PlayerConfiguration(
      title: playerTitle,
      bufferSize: playerBufferSize,
      logLevel: AppSettingsController.instance.logEnable.value ? MPVLogLevel.debug : MPVLogLevel.error,
    ),
  );

  /// 本实例的 mpv 缓存上限（字节）。
  ///
  /// media_kit 默认 32MiB，会写进 mpv 的 `demuxer-max-bytes`；四路同时跑就是 128MiB 起，
  /// 所以副格走设置项压低（`LiveRoomController` 覆写），主格保持默认不动。
  int get playerBufferSize => 32 * 1024 * 1024;

  /// 本实例的 mpv 前向预读秒数，喂给 [buildLiveCacheProperties] 的 `cache-secs`。
  ///
  /// 低延迟优先：多留 1 秒预读就多 1 秒画面与弹幕的错位；站点特例
  /// （Twitch）由 `LiveRoomController` 覆写。
  int resolvePlayerCacheSecs(bool doubleBuffering) => doubleBuffering ? 3 : 1;

  /// 播放器标题：多开时每格带槽位，便于在 mpv 日志里区分是哪一路。
  ///
  /// 注意它们同在一个进程里，Windows 音量合成器按进程分会话，所以标题**不会**
  /// 拆出四条音量滑块——真正的按格音量靠 [resolveTargetVolume]。
  String get playerTitle => "Golive Player";

  /// 本实例此刻该用的 mpv 音量（百分比）。
  ///
  /// 单开路径就是全局总音量；多开时 `LiveRoomController` 覆写成「聚焦格用总音量、
  /// 其余格开了压低才按设置压低」。
  double resolveTargetVolume() => AppSettingsController.instance.playerVolume.value;

  /// 把 [resolveTargetVolume] 的结果下发给 mpv。
  Future<void> applyTargetVolume() async {
    if (player.platform is! NativePlayer) {
      return;
    }
    await player.setVolume(resolveTargetVolume());
  }

  /// 是否允许做窗口级操作（全屏 / 小窗 / PiP / 自动全屏）。
  ///
  /// 多开时窗口只有一个，只有页面主格能碰，副格一律 false。
  bool get allowsWindowOps => true;

  /// 是否处于多开播放中（含聚集态与折叠态）。小窗等在多开下整体禁用。
  bool get multiPlayActive => false;

  /// 切到后台时**这一路**该不该被暂停——由「进入后台自动暂停」单独决定。
  ///
  /// 交给 `Video` 的 `pauseUponEnteringBackgroundMode` / `resumeUponEnteringForegroundMode`
  /// 之前必须过这一道：media_kit_video 那两个开关是绑在 widget 生命周期上的。
  ///
  /// 只由「进入后台自动暂停」决定：媒体控制（通知栏/锁屏/前台服务）与它不再互斥，
  /// 开着媒体控制时暂停后仍能从锁屏按播放回来。
  ///
  /// 读的是 Rx 的 `.value`，所以调用点必须在 `Obx` 里面——设置页是压在直播间之上的路由，
  /// 回来的时候若不重建 `Video`，这两个初始参数就还带着旧值。
  bool get pauseOnBackground {
    return AppSettingsController.instance.playerAutoPause.value;
  }

  bool _configuredBilibili = false;
  int _initializeGeneration = 0;

  /// 把当前目标 URL 解析出的代理地址写入 mpv 的 `http-proxy` 属性（空串表示直连）。
  Future<void> applyPlayerProxy(String? proxyUrl) async {
    if (player.platform is! NativePlayer) {
      return;
    }
    final pp = player.platform as NativePlayer;
    if (pp.disposed) {
      return;
    }
    final props = buildPlayerProxyProperties(proxyUrl: proxyUrl);
    for (final entry in props.entries) {
      await pp.setProperty(entry.key, entry.value);
    }
  }

  /// 初始化播放器并设置 ao 参数
  Future<void> initializePlayer({bool androidBilibili = false}) async {
    final generation = ++_initializeGeneration;
    var pp = player.platform as NativePlayer;
    // 设置音频输出驱动
    if (AppSettingsController.instance.customPlayerOutput.value) {
      await pp.setProperty(
        'ao',
        AppSettingsController.instance.audioOutputDriver.value,
      );
    } else if (Platform.isLinux) {
      await pp.setProperty('ao', 'alsa');
    }
    if (pp.disposed || generation != _initializeGeneration) return;
    // 音量上限：mpv 默认 130，这里以设置项为准（100 即不放大）
    await pp.setProperty(
      'volume-max',
      AppSettingsController.instance.playerMaxVolume.value.toString(),
    );
    if (pp.disposed || generation != _initializeGeneration) return;
    // media_kit 仓库更新导致的问题，临时解决办法
    if (Platform.isAndroid) {
      // 换房会复用同一个 mpv，离开 B 站时清除只适用于直链的配置。
      if (androidBilibili || _configuredBilibili) {
        String? caFile;
        if (androidBilibili) {
          try {
            caFile = await const MethodChannel('com.golive.app/player').invokeMethod<String>('getCaFile');
          } on Exception catch (e) {
            Log.w('读取 Android 信任根失败，保留播放器证书校验：$e');
          }
          if (pp.disposed || generation != _initializeGeneration) return;
        }
        final bilibiliProps = buildAndroidBilibiliProperties(
          enabled: androidBilibili,
          previouslyConfigured: _configuredBilibili,
          caFile: caFile,
        );
        // 开启时先置位，确保写入中途被换房打断后，新房间也能识别并完成恢复；
        // 关闭时等全部属性恢复完毕再清零，确保恢复中途被打断后仍会继续恢复。
        if (androidBilibili) {
          _configuredBilibili = true;
        }
        for (final entry in bilibiliProps.entries) {
          if (pp.disposed || generation != _initializeGeneration) return;
          await pp.setProperty(entry.key, entry.value);
        }
        if (pp.disposed || generation != _initializeGeneration) return;
        if (!androidBilibili) {
          _configuredBilibili = false;
        }
      }
      // 通过错误参数强制media_kit不seek, 解决了加载-pause-seek 在直播流上的开屏问题
      await pp.setProperty('force-seekable', 'yes');
      // media_kit 在安卓上把 sub-font-provider 设为 none，而安卓版 libass 又用
      // --disable-require-system-font-provider 编译、不带 fontconfig，默认字体族
      // "sans-serif" 无从解析。结果是 stats.lua 的 OSD 其实渲染了却一个字形都画不出
      // （日志：osd/libass: can't find selected font provider + failed to find any
      // fallback）。libass 只按族名精确匹配，族名不存在时同样静默空白，所以这里挑
      // 一个目录里确实有字体文件的族，而不是无条件写死 Roboto。
      const fontCandidates = [
        ('/system/fonts', 'Roboto-Regular.ttf', 'Roboto'),
        ('/product/fonts', 'Roboto-Regular.ttf', 'Roboto'),
        ('/system/fonts', 'DroidSans.ttf', 'Droid Sans'),
        ('/system/fonts', 'NotoSans-Regular.ttf', 'Noto Sans'),
      ];
      var fontsDir = fontCandidates.first.$1;
      String? fontFamily;
      for (final (dir, file, family) in fontCandidates) {
        if (File('$dir/$file').existsSync()) {
          fontsDir = dir;
          fontFamily = family;
          break;
        }
      }
      await pp.setProperty('osd-fonts-dir', fontsDir);
      await pp.setProperty('sub-fonts-dir', fontsDir);
      if (fontFamily != null) {
        await pp.setProperty('osd-font', fontFamily);
        await pp.setProperty('sub-font', fontFamily);
      } else {
        Log.d('OSD 字体：$fontsDir 下未找到可用字体，mpv 内置 OSD 可能无法显示文字');
      }
    }
    // 直播缓存策略：属性表由 [buildLiveCacheProperties] 生成（键值被
    // test/player_cache_policy_test.dart 钉住），这里只按序下发。
    // hls流/令牌流/.. 根据mdk-sdk作者回复, rtsp 在 ffmpeg存在内存泄露, 这意味着我们只能等待修复
    // temporary fix of android platform
    await applyLiveCache();
    if (pp.disposed || generation != _initializeGeneration) return;
    // bili/douyin流存在时间戳跳变问题
    // 真机建议-空间换内存-暂时不需要
    //  windows:
    //  icc-cache-dir = "~~/cache/icc";
    //  gpu-shader-cache-dir = "~~/cache/shader"
    //  watch-later-dir = "~~/cache/watch_later"
    // NVIDIA RTX VSR 支持 (Windows 平台)
    if (Platform.isWindows && AppSettingsController.instance.enableRtxVsr.value) {
      await pp.setProperty('hwdec', 'd3d11va');
      await pp.setProperty('vf', 'd3d11vpp=scale=2:scaling-mode=nvidia');
    }
    await applyVolumeNormalize();
    if (AppSettingsController.instance.logEnable.value) {
      await logPlayerProperties();
    }
  }

  /// 按开关为当前播放器挂载或清空音量均衡滤波链。
  ///
  /// 开启时固定使用 -14 LUFS；`af` 属性支持运行时修改，mpv 会自动重建音频滤波链。
  Future<void> applyVolumeNormalize() async {
    if (player.platform is! NativePlayer) {
      return;
    }
    final pp = player.platform as NativePlayer;
    if (!AppSettingsController.instance.volumeNormalize.value) {
      _volumeNormalizePending = false;
      await pp.setProperty('af', '');
      return;
    }
    // 内核缺滤镜时不再尝试：挂上去必然 af 链初始化失败 → 音频轨道被禁用（静音）。
    if (_volumeNormalizeUnsupported) {
      return;
    }
    _volumeNormalizePending = true;
    await pp.setProperty('af', volumeNormalizeAF());
  }

  /// 把设置里的最大音量下发给播放器的 volume-max，播放中即时生效。
  ///
  /// mpv 对越界的 volume 是拒绝写入而不是夹紧，且调低 volume-max 不会把已有的
  /// volume 拉回来（实测：上限降到 100 后 volume 仍读作 130）。所以下完上限要补写
  /// 一次当前音量——设置侧的 setPlayerMaxVolume 已把它夹进新上限。
  Future<void> applyPlayerMaxVolume() async {
    if (player.platform is! NativePlayer) {
      return;
    }
    final pp = player.platform as NativePlayer;
    await pp.setProperty(
      'volume-max',
      AppSettingsController.instance.playerMaxVolume.value.toString(),
    );
    // 必须走 applyTargetVolume 而不是直接写全局音量：多开时非聚焦格若开了压低，
    // 要按比例压低，直写总音量会把 ducking 冲掉。
    await applyTargetVolume();
  }

  /// 匹配播放器日志，自愈「内核缺滤镜」的情况。
  ///
  /// mpv 挂了不存在的滤镜时，af 链初始化失败会走 error_on_track 直接禁用音频轨道
  /// （player/audio.c 的 "Audio filter initialized failed!"），没有"跳过滤波器继续播"
  /// 的回退，表现就是无声。这里清掉滤波链、标记本会话不再尝试，并让宿主重连恢复声音。
  void checkVolumeNormalizeFailed(PlayerLog event) {
    if (!_volumeNormalizePending || !event.text.contains('Audio filter initialized failed')) {
      return;
    }
    _volumeNormalizePending = false;
    _volumeNormalizeUnsupported = true;
    // 让开关如实反映本次会话不可用；不落盘，重启后仍按用户选择尝试。
    AppSettingsController.instance.volumeNormalize.value = false;
    Log.d('音量均衡：内核缺少音频滤镜（af 链初始化失败），自动关闭');
    Future(() async {
      if (player.platform is NativePlayer) {
        await (player.platform as NativePlayer).setProperty('af', '');
      }
      SmartDialog.showToast('音量均衡不可用：播放内核未编译音频滤镜，已自动关闭并重连');
      onVolumeNormalizeUnavailable();
    });
  }

  /// 音量均衡滤波链初始化失败且已清理后的回调。
  ///
  /// af 链失败时 mpv 已通过 error_on_track 禁用音频轨道，仅清掉 `af` 不会自动恢复
  /// 出声，宿主需要重连当前线路（重新拉流）。
  void onVolumeNormalizeUnavailable() {}

  /// 回读 mpv 属性并写入日志（仅在「日志」开关打开时调用）。
  ///
  /// 用途：确认 [initializePlayer] 里的 `setProperty` 是否真的生效——由于
  /// media_kit 丢弃了 mpv 的返回码，设置失败是静默的。输出的每一行格式为
  /// `属性名 = 实际值`，`<空>` 表示 mpv 不认识该属性或当前取不到值。
  ///
  /// 只在起播前采集一次：此时 mpv 还没打开媒体，运行时统计类属性本来就没有值，
  /// 那些数字请看 OSD 浮层。
  Future<void> logPlayerProperties() async {
    if (player.platform is! NativePlayer) {
      return;
    }
    final pp = player.platform as NativePlayer;
    final lines = <String>[
      'mpv 属性回读 platform=${Platform.operatingSystem} '
          'doubleBuffering=${AppSettingsController.instance.videoDoubleBuffering.value}',
    ];
    for (final name in _kPlayerConfigProps) {
      var value = '';
      try {
        value = await pp.getProperty(name);
      } catch (e) {
        value = '<读取异常: $e>';
      }
      final safeValue = name == 'http-proxy' ? LogSanitizer.redactUrl(value) : value;
      lines.add('  $name = ${safeValue.isEmpty ? '<空>' : safeValue}');
    }
    Log.d(lines.join('\n'));
  }

  /// 读取自动换线所需的运行时指标。
  ///
  /// 这些属性只在媒体打开后存在，因此不能放进 [initializePlayer] 的配置回读表。
  /// 单次读取失败保持为空值，由 [PlaybackHealthSample] 退化成保守判定，绝不能
  /// 因某一版 libmpv 不认识属性就让监控本身抛错。
  Future<PlaybackHealthSample?> readPlaybackHealth() async {
    if (player.platform is! NativePlayer) {
      return null;
    }
    final pp = player.platform as NativePlayer;
    const names = <String>[
      'pause',
      'paused-for-cache',
      'cache-speed',
      'demuxer-cache-duration',
      'cache-buffering-state',
      'video-bitrate',
    ];
    final props = <String, String>{};
    for (final name in names) {
      try {
        props[name] = await pp.getProperty(name);
      } catch (_) {
        // 属性不可用：保留缺省值，交由判定器忽略该信号。
      }
    }
    return PlaybackHealthSample.fromMpvProperties(props);
  }

  /// 当前是否处于「有音频但没有视频轨」的状态。
  ///
  /// mpv 在解码器初始化失败时会 `deselect track` 丢掉视频轨、继续播音频，此时
  /// `playing` 仍为 true 且**不再产生错误事件**——只靠 `player.stream.error`
  /// 驱动的换线逻辑因此永远走不到，表现为「黑屏但有声」。
  ///
  /// 判据是 mpv 的 `vid` 属性：正常播放时是轨道编号（如 `1`），视频轨被放弃后
  /// 变成 `no`。读取失败按「有视频」处理，避免误判导致无谓换线。
  Future<bool> hasNoVideoTrack() async {
    if (player.platform is! NativePlayer) {
      return false;
    }
    try {
      final vid = await (player.platform as NativePlayer).getProperty('vid');
      return vid.trim().toLowerCase() == 'no';
    } catch (_) {
      return false;
    }
  }

  /// 视频控制器
  late final videoController = VideoController(
    player,
    configuration: AppSettingsController.instance.customPlayerOutput.value
        ? VideoControllerConfiguration(
            vo: AppSettingsController.instance.videoOutputDriver.value,
            hwdec: AppSettingsController.instance.videoHardwareDecoder.value,
          )
        : AppSettingsController.instance.playerCompatMode.value
            ? const VideoControllerConfiguration(
                vo: 'mediacodec_embed',
                hwdec: 'mediacodec',
              )
            : VideoControllerConfiguration(
                enableHardwareAcceleration: AppSettingsController.instance.hardwareDecode.value,
                androidAttachSurfaceAfterVideoParameters: false,
              ),
  );
}

/// 播放器居中提示的停留时长。
///
/// 手势音量/亮度由拖动过程实时驱动，这里只服务「一次性动作」的反馈
/// （快捷键、条带按钮、锁定、静音）。
const Duration kPlayerTipDuration = Duration(milliseconds: 900);

mixin PlayerStateMixin on PlayerMixin {
  bool draggingTimeShift = false;

  void setDraggingTimeShift(bool dragging) {
    draggingTimeShift = dragging;
    resetHideControlsTimer();
  }

  ///音量控制条计时器
  Timer? hidevolumeTimer;

  /// 是否进入桌面端小窗
  RxBool smallWindowState = false.obs;

  /// 是否显示弹幕
  RxBool showDanmakuState = false.obs;

  /// 是否显示控制器
  RxBool showControlsState = false.obs;

  /// 是否显示设置窗口
  RxBool showSettingState = false.obs;

  /// 是否显示弹幕设置窗口
  RxBool showDanmakuSettingState = false.obs;

  /// 是否处于锁定控制器状态
  RxBool lockControlsState = false.obs;

  /// 是否处于全屏状态
  RxBool fullScreenState = false.obs;

  /// 播放器此刻是否在出声（`player.stream.playing` 的最近一次值）。
  ///
  /// `playbackPlaying` 是给快捷键/媒体控制用的即时读数（直接问 `player.state`），
  /// 不参与 Obx 订阅；条带上的播放/暂停按钮要在暂停、恢复时翻面，必须有这份
  /// 可订阅镜像。EOS 时 mpv 的 `playing` 可能仍为 true，completed 事件里同步落回
  /// false，与 `playbackPlaying` 的口径保持一致。
  RxBool playingState = false.obs;

  /// 是否处于窗口最大化状态
  RxBool windowMaxState = false.obs;

  /// 显示手势Tip
  RxBool showGestureTip = false.obs;

  /// 手势Tip文本
  RxString gestureTipText = "".obs;

  /// 居中提示的自动隐藏计时器（见 [showCenterTip]）。
  Timer? centerTipTimer;

  /// 居中读数此刻归拖动手势管（音量拖拽进行中）。
  ///
  /// 拖动自己负责按下显示、抬起收起，因此一次性提示的计时器到点时不能把它关掉：
  /// 拖动途中按了 `M`/`L` 之类的快捷键，`showCenterTip` 会开一个计时器，没有这道
  /// 闸，读数会在手指还按着的时候消失。
  bool gestureTipHeldByDrag = false;

  /// 在画面正中短暂展示一条提示。
  ///
  /// 手势音量/亮度、键盘快捷键、条带按钮共用同一块浮层（[showGestureTip]）：
  /// 同一个动作不管从哪条入口触发，反馈都落在同一个位置、同一种样式。
  void showCenterTip(String text, {Duration duration = kPlayerTipDuration}) {
    gestureTipText.value = text;
    showGestureTip.value = true;
    centerTipTimer?.cancel();
    centerTipTimer = Timer(duration, () {
      if (gestureTipHeldByDrag) {
        return;
      }
      showGestureTip.value = false;
    });
  }

  /// 显示提示底部Tip
  RxBool showBottomTip = false.obs;

  /// 是否显示OSD统计信息（应用自绘浮层）
  RxBool showOSDStats = false.obs;

  /// mpv 内置 OSD（stats.lua）是否已开
  RxBool showMPVOSDStats = false.obs;

  /// Stats 覆盖层当前是否可见（按设置里的后端解释，供播放信息里的开关显示）
  bool get osdStatsVisible =>
      AppSettingsController.instance.osdBackend.value == "mpv" ? showMPVOSDStats.value : showOSDStats.value;

  /// 提示底部Tip文本
  RxString bottomTipText = "".obs;

  /// 自动隐藏控制器计时器
  final editingLayout = false.obs;
  Timer? hideControlsTimer;

  /// 自动隐藏提示计时器
  Timer? hideSeekTipTimer;

  /// 是否为竖屏直播间
  var isVertical = false.obs;

  Widget? danmakuView;

  var showQualites = false.obs;
  var showLines = false.obs;

  /// 隐藏控制器
  void hideControls() {
    showControlsState.value = false;
    hideControlsTimer?.cancel();
  }

  void setLockState() {
    lockControlsState.value = !lockControlsState.value;
    if (lockControlsState.value) {
      showControlsState.value = false;
    } else {
      showControlsState.value = true;
    }
    // 提示放在这里而不是调用方：两侧锁定钮与快捷键 `L` 走同一个入口，
    // 反馈不会只出现在其中一条路径上。
    showCenterTip(lockControlsState.value ? "控制条已锁定" : "控制条已解锁");
  }

  /// 显示控制器
  void showControls() {
    showControlsState.value = true;
    resetHideControlsTimer();
  }

  /// 开始隐藏控制器计时
  /// - 当点击控制器上时功能时需要重新计时
  void resetHideControlsTimer() {
    hideControlsTimer?.cancel();
    if (draggingTimeShift) return;
    if (editingLayout.value) return;

    hideControlsTimer = Timer(const Duration(seconds: 5), hideControls);
  }

  void updateScaleMode() {
    final resolved = resolvePlayerFit(effectiveScaleModeForFit());
    // update() 的 aspectRatio 是 copyWith 语义：null 表示「维持旧值」而不是「解锁」。
    // 从 16:9/4:3/自定义 切回 适应/拉伸/铺满 时必须把流原始比例传回去才能顶掉锁定
    // （与原内联实现一致；null 只在 Video 构造参数那一路才等于自动比例）。
    final aspectRatio = resolved.aspectRatio ??
        (player.state.width != null && player.state.height != null ? player.state.width! / player.state.height! : null);
    globalPlayerKey.currentState?.update(
      aspectRatio: aspectRatio,
      fit: resolved.fit,
    );
  }

  /// 本实例该用哪个 scaleMode 算 fit：`LiveRoomController` 覆写成「按格覆盖优先」。
  /// 基类（非直播间控制器）就读全局。
  int effectiveScaleModeForFit() => AppSettingsController.instance.scaleMode.value;
}

mixin PlayerDanmakuMixin on PlayerStateMixin {
  /// 弹幕控制器
  DanmakuController? danmakuController;

  bool get hideLiveDanmaku => false;

  /// 强制指定的弹幕字号（逻辑像素）。
  ///
  /// 单开时为 null：`buildDanmuView` 按弹幕区**实际高度**换算（见
  /// [applyAreaDanmakuFontSize]）。多开时每格高度都不同，由 `MultiPlaySession`
  /// 按格子实际高度算好写进来，单画面口径让位。
  double? danmakuFontSizeOverride;

  /// 单画面最后一次按弹幕区实际高度生效的字号。
  ///
  /// 退出多开时用它无缝回填，避免先跳回基准字号、下一帧再收敛的闪动。
  double? lastAreaScaledDanmakuFontSize;

  double? _pendingAreaFontSize;
  Timer? _areaFontDebounce;

  void initDanmakuController(DanmakuController e) {
    danmakuController = e;
  }

  /// 弹幕开关的唯一入口：条带按钮、`⋮` 抽屉、移动端条带与快捷键都走这里，
  /// 开关状态与居中提示不会因为入口不同而缺失。
  void toggleDanmaku() {
    showDanmakuState.value = !showDanmakuState.value;
    showCenterTip(showDanmakuState.value ? "弹幕已开启" : "弹幕已关闭");
  }

  /// 设置按格字号并即时生效（弹幕控制器还没建时只记下 override，建的时候会用到）。
  void applyDanmakuFontSize(double fontSize) {
    if (danmakuFontSizeOverride == fontSize) {
      return;
    }
    danmakuFontSizeOverride = fontSize;
    final option = danmakuController?.option;
    if (option != null) {
      updateDanmuOption(option.copyWith(fontSize: fontSize));
    }
  }

  /// 按弹幕区实际高度算出的目标字号，防抖后落地（单画面口径）。
  ///
  /// `canvas_danmaku` 在 fontSize 变化时会清空屏上正在飞的弹幕，所以不能每帧都
  /// 下发：窗口拖动期间布局逐帧变化，这里只在数值稳定约 150ms 后应用一次。
  void applyAreaDanmakuFontSize(double fontSize) {
    // 多开时由按格路径接管（`MultiPlaySession.applyTileDanmakuFontSize`）
    if (multiPlayActive || danmakuFontSizeOverride != null) {
      return;
    }
    if (lastAreaScaledDanmakuFontSize == fontSize) {
      _areaFontDebounce?.cancel();
      _areaFontDebounce = null;
      _pendingAreaFontSize = null;
      return;
    }
    if (_pendingAreaFontSize == fontSize) {
      // 与已排队的目标一致：不重置计时，让它按时落地
      return;
    }
    _pendingAreaFontSize = fontSize;
    _areaFontDebounce?.cancel();
    _areaFontDebounce = Timer(const Duration(milliseconds: 150), () {
      _areaFontDebounce = null;
      _pendingAreaFontSize = null;
      lastAreaScaledDanmakuFontSize = fontSize;
      final option = danmakuController?.option;
      if (option != null && option.fontSize != fontSize) {
        updateDanmuOption(option.copyWith(fontSize: fontSize));
      }
    });
  }

  /// 清掉按格字号，回到「按弹幕区高度缩放」口径（退出多开时用）。
  ///
  /// 回填上一次单画面生效的字号而不是基准值：退出多开时窗口尺寸已被还原，
  /// 两者几乎一致，画面不会跳；随后下一帧布局再把它收敛到精确值。
  void clearDanmakuFontSizeOverride() {
    if (danmakuFontSizeOverride == null) {
      return;
    }
    danmakuFontSizeOverride = null;
    final option = danmakuController?.option;
    if (option != null) {
      updateDanmuOption(
        option.copyWith(
          fontSize: lastAreaScaledDanmakuFontSize ?? AppSettingsController.instance.danmuSize.value,
        ),
      );
    }
  }

  void updateDanmuOption(DanmakuOption? option) {
    if (option == null) return;
    danmakuController?.updateOption(option);
  }

  void disposeDanmakuController() {
    _areaFontDebounce?.cancel();
    _areaFontDebounce = null;
    _pendingAreaFontSize = null;
    danmakuController?.clear();
  }

  void addDanmaku(List<DanmakuContentItem> items) {
    if (hideLiveDanmaku || !showDanmakuState.value) {
      return;
    }
    for (var item in items) {
      danmakuController?.addDanmaku(item);
      _applyDanmakuEmoticon(item);
    }
  }

  /// 表情包弹幕的渲染接管。
  ///
  /// 弹幕库只认纯文本，这里用它公开的 [DanmakuController] 接口做后置替换：
  /// 先让库按占位符文本入轨，等图片取回后再把该条的位图换成「文本 + 表情」的
  /// 行内混排版本，并把该 [DanmakuItem] 的宽高改写成位图尺寸。
  ///
  /// 已知限制：库的滚动轨道是等高网格、排轨只看入轨时的文本宽高，改写尺寸后
  /// 不会重排。行内小表情与占位符文本尺寸接近、看不出来；大表情
  /// （[LiveMessageEmoticon.large]）比占位符文本宽高都大，会与同轨 / 相邻轨的
  /// 弹幕重叠——这是接受了的取舍，真要让位得改 canvas_danmaku 的排轨。
  ///
  /// 取图失败 / 弹幕已过期时直接放弃替换 —— 库渲染的占位符文本就是兜底表现，
  /// 不会出现空白弹幕。
  void _applyDanmakuEmoticon(DanmakuContentItem item) {
    final extra = item.extra;
    if (!DanmakuEmoticonRenderer.canRender(extra)) {
      return;
    }
    final controller = danmakuController;
    if (controller == null) {
      return;
    }
    unawaited(
      DanmakuEmoticonRenderer.apply(
        controller: controller,
        content: item,
        emoticons: extra as List<LiveMessageEmoticon>,
      ),
    );
  }
}

mixin PlayerSystemMixin on PlayerMixin, PlayerStateMixin, PlayerDanmakuMixin {
  final DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
  final VolumeController volumeController = VolumeController.instance;
  final pip = Floating();
  StreamSubscription<PiPStatus>? _pipSubscription;

  /// 初始化一些系统状态
  void initSystem() async {
    if (Platform.isAndroid || Platform.isIOS) {
      volumeController.showSystemUI = false;
    }

    // 屏幕常亮不在这里开：它跟着「这一路在不在播」走，由直播间的
    // ScreenAwakeService 按路持有（多开引用计数），播放器只负责出声画。

    // 开始隐藏计时
    resetHideControlsTimer();
  }

  /// 释放一些系统状态
  Future resetSystem() async {
    _pipSubscription?.cancel();
    //pip.dispose();
    // 若此前处于全屏（系统栏被隐藏），恢复显示时同样需要等待平台重新上报
    if (fullScreenState.value) {
      SystemUiBottomInset.markRestoring();
    }
    await SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.edgeToEdge,
      overlays: SystemUiOverlay.values,
    );

    await setPortraitOrientation();
    if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
      // 亮度重置,桌面平台可能会报错,暂时不处理桌面平台的亮度
      try {
        await ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
      } catch (e) {
        Log.logPrint(e);
      }
    }
  }

  /// 进入全屏。
  ///
  /// [osFullScreen] 为 false 时只做「应用内全屏」：页面切到全屏骨架、视频铺满
  /// **当前窗口**，不动 OS 窗口（不隐藏标题栏、不最大化、不进退全屏）。
  /// 桌面右键走这条路径（与 PiliNara 一致）；移动端忽略该参数。
  ///
  /// 小窗态没有「应用内全屏」可言（窗口本身就是几百像素的浮窗），调用方即使传
  /// false 也强制走 OS 全屏——那条路径会先正确释放小窗的锁定与置顶。
  void enterFullScreen({bool osFullScreen = true}) async {
    fullScreenState.value = true;
    if (Platform.isAndroid || Platform.isIOS) {
      //全屏
      SystemUiBottomInset.markHidden();
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: []);
      if (!isVertical.value) {
        //横屏
        setLandscapeOrientation();
      }
    } else {
      // 应用内全屏：只翻 Dart 侧的页面形态。窗口几何 / 标题栏 / 置顶都不属于
      // 这次转换——没有采还原点，也没有 OS 操作，退出时自然不用还原（见 exitFull
      // 的 `_osFullScreenApplied` 分支）。
      //
      // 这里**不改** `_osFullScreenApplied`：它记的是「OS 窗口是否被本方法改动过」，
      // 而不是「这次调用走哪条分支」。清除只发生在 exitFull 成功还原之后。
      if (!osFullScreen && !smallWindowState.value) {
        return;
      }
      // todo: animation isn't smooth...
      // fix: pip->full->normal bug
      // 不再考虑从什么状态切换，逻辑混乱，而是确定窗口状态直接设置属性
      // 记忆进入全屏前的状态（几何 + 最大化标记），退出全屏时消费。
      // 此刻窗口仍在窗口态，采到的才是「退出全屏要落回去的那个」尺寸；
      // 小窗→全屏这条路径上离开窗口态那一刻已经采过，这里不会重复覆盖。
      //
      // 旗标必须在第一个 await 之前立起来：后面任何一步平台调用抛错/被中途
      // 退出打断，exitFull 都还知道该走还原分支，不会把窗口留在半转换态。
      // 保守置 true 是安全的——exitFull 的还原体对几何字段逐个判空。
      _osFullScreenApplied = true;
      await _captureNormalGeometry();
      smallWindowState.value = false; // no pip
      WindowService.instance.isPIP = smallWindowState.value;
      // 小窗→全屏：先释放纵横比约束，后全屏（次序铁律）
      if (WindowService.instance.pipAspectLocked) {
        await WindowService.instance.releasePipAspect();
      }
      await WindowService.instance.restoreNormalMinimumSize();
      _unbindPipAspectListener();
      await windowManager.setFullScreen(true); // in full
      await windowManager.setTitleBarStyle(TitleBarStyle.hidden); // no title
      await windowManager.setAlwaysOnTop(false);
    }
    //danmakuController?.clear();
  }

  /// 退出全屏
  void exitFull() async {
    // todo: 还应该关闭所有的dialog
    Utils.hideRightDialog();
    SmartDialog.dismiss();
    // 小窗态下 fullScreenState 同样为 true，双击/ESC/返回键都会汇入本方法。
    // 小窗清理（置顶、纵横比锁定、最小尺寸、isPIP）只在 exitSmallWindow 里，
    // 直接走下面的全屏分支会把这些状态残留下来，故此处整单转交。
    if (smallWindowState.value) {
      await exitSmallWindow();
      return;
    }
    if (Platform.isAndroid || Platform.isIOS) {
      // 系统栏即将恢复：若设备不再上报恢复后的 inset，用进全屏前的高度兜底
      SystemUiBottomInset.markRestoring();
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.edgeToEdge,
        overlays: SystemUiOverlay.values,
      );
      setPortraitOrientation();
    } else {
      // 应用内全屏进去的那一次没碰过 OS 窗口：没有要退的全屏、没有要还原的
      // 几何、标题栏也一直是 normal。把整段窗口还原跳过后，只剩页面形态回退。
      if (_osFullScreenApplied) {
        // 退回原来的大小
        if (windowMaxState.value) {
          // 先最大化再退出全屏，确保 Windows 下恢复为最大化态而不发生尺寸回弹。
          await windowManager.maximize();
          windowManager.setFullScreen(false);
        } else {
          // 退 OS 全屏必须排在还原**之前**（原先是反的，正是「小窗→全屏→双击退出」
          // 掉进一块小窗尺寸的窗口态、既不在小窗也不在全屏的原因）：
          //
          // window_manager 0.5.2 的 Windows 实现里，`setFullScreen(false)` 自己就会把
          // 窗口摆回「进全屏那一刻」的外框（C++ 的 `g_frame_before_fullscreen`）。而
          // 从小窗进全屏时 OS 窗口一直停在小窗外框——`enterFullScreen` 只把 Dart 侧的
          // `smallWindowState` 翻成 false，没碰几何——所以那份「全屏前外框」就是小窗
          // 矩形。还原点若抢在它前面落，就被这次回弹整个顶掉：两个旗标都已是 false
          // （UI 已经是窗口化），窗口却停在几百 px 的小框里。
          //
          // 这里必须 await：不 await 它就排到后面几笔之后才落地，等于什么都没改。
          await windowManager.setFullScreen(false);
          // 只在非最大化时显式还原（进全屏前若是最大化态，上面那条臂才是正解，
          // 那时紧跟 setSize 反而会把最大化顶掉）。
          //
          // 落在这段时 OS 已退出全屏，setSize/setPosition 是本臂最后一笔摆窗，不
          // 会被谁顶掉。口径也对得上：`getSize`/`setPosition` 走 GetWindowRect、
          // `setSize` 走 SetWindowPos，两边都是**外框**，所以还原点原样落回；
          // 随后 setTitleBarStyle(normal) 只带 SWP_NOSIZE|SWP_FRAMECHANGED，外框
          // 不变、让出去的是客户区，与「没进过小窗的正常窗口态」完全一致。
          // （反过来把退全屏放后面就是原来的 bug：那笔不 await 的回弹排在还原之后
          // 落地，外框被改回小窗矩形。）
          if (_lastWindowSize != null) {
            await windowManager.setSize(_lastWindowSize!);
          }
          if (_lastWindowPosition != null) {
            await windowManager.setPosition(_lastWindowPosition!);
          }
        }
        Log.d(
          'last_window_size:${_lastWindowSize?.width}__${_lastWindowSize?.height}',
        );
        Log.d(
          'last_window_position:${_lastWindowPosition?.dx}__${_lastWindowPosition?.dy}',
        );
        windowManager.setTitleBarStyle(TitleBarStyle.normal);
        _consumeNormalGeometry();
        _osFullScreenApplied = false;
      }
    }
    fullScreenState.value = false;
    //danmakuController?.clear();
  }

  Size? _lastWindowSize;
  Offset? _lastWindowPosition;

  /// 采还原点时窗口是否处于最大化（`_lastWindowSize/_lastWindowPosition` 存的是它的
  /// 「还原态」矩形，见 `_captureNormalGeometry`）。退出小窗据此重新最大化；不能读
  /// `windowMaxState` 那个 Rx——进小窗时的 `unmaximize()` 会经 `onWindowUnmaximize`
  /// 把它清掉。
  bool _lastWindowMaximized = false;

  /// 窗口态（非全屏、非小窗）的几何，用于退出全屏/小窗时还原。
  ///
  /// 「谁先离开窗口态谁捕获」：原先只有 `enterSmallWindow` 写这两个字段，
  /// 于是从全屏进小窗时记下来的是满屏几何，退出小窗后窗口停在满屏大小——
  /// 这就是全屏里那颗「小窗播放」按钮原来不敢放的原因。
  bool _normalGeometryCaptured = false;

  /// 当前这次 `fullScreenState == true` 是否真的把 OS 窗口切成了全屏。
  ///
  /// 桌面右键进的是「应用内全屏」（只铺满当前窗口），进去时没采还原点、没动
  /// 标题栏；`exitFull` 若照旧无条件走窗口还原，会把一个本来正常的窗口按一份
  /// 从未采集过的（或上一代残留的）还原点重摆一遍。按这个标记决定是否做窗口还原。
  bool _osFullScreenApplied = false;

  Future<void> _captureNormalGeometry() async {
    // 只有「控制器认为自己已经回到窗口态」时才允许重采。
    // 这道守卫仍是必要的：OS 侧还有一条不经过本控制器的退全屏（用户在窗口管理器
    // 层面退掉，或系统栏/任务栏那类外部动作），那时标志与 fullScreenState 都停在
    // true——暴露的是**一代过期**：ghost 全屏期间若改过窗口大小，下一次进全屏的
    // re-capture 会被这道守卫挡掉，还原点仍是改大小之前那份。
    // 不会永久卡死：exitFull 与 exitSmallWindow 两个消费点都会把标志清回 false，
    // 走过任意一条正常退出路径后重采就恢复。
    // （鼠标第四键原先正是这条绕过路径；现已与 Esc 同源，补发 kEscapePressed 交回
    // exitFull，见 main.dart。）
    if (_normalGeometryCaptured && (fullScreenState.value || smallWindowState.value)) {
      return;
    }
    // 先抢占标志、后 await 赋值：标志若在三段 await 之后才置 true，
    // 快速连点两次转换会双双越过守卫，把满屏矩形当成还原点采进去。
    _normalGeometryCaptured = true;
    final maximized = await windowManager.isMaximized();
    // 还原点必须是「窗口化态」的几何。Windows 最大化态下 getSize()/getPosition()
    // 返回的是铺满工作区的最大化矩形（边还伸到屏外），拿它当还原点，退出小窗/全屏的
    // setSize/setPosition 会把窗口顶成越屏大窗；改用 rcNormalPosition（还原态矩形）。
    final normal = maximized ? WindowService.instance.normalBounds() : null;
    if (normal != null) {
      _lastWindowSize = normal.size;
      _lastWindowPosition = normal.topLeft;
    } else {
      _lastWindowSize = await windowManager.getSize();
      _lastWindowPosition = await windowManager.getPosition();
    }
    _lastWindowMaximized = maximized;
    windowMaxState.value = maximized;
  }

  /// 退出到窗口态时消费还原点，下一次进全屏重新采。
  void _consumeNormalGeometry() {
    _normalGeometryCaptured = false;
    _lastWindowMaximized = false;
  }

  /// 当前应锁定的「widget 实际显示比例」（与 buildMediaPlayer 的 scaleMode 语义一致）。
  ///
  /// 走 `effectiveScaleModeForFit()` 而不是直读全局：PiP 锁定的必须正是画面上
  /// 在播的比例；`LiveRoomController` 会把它覆写成「按格覆盖优先」，读全局时
  /// 带着按格覆盖进小窗会锁错外框（与 `tileAspect()`/`updateScaleMode` 同一口径）。
  double _currentDisplayAspect() => PipAspectCalculator.resolveDisplayAspect(
        scaleMode: effectiveScaleModeForFit(),
        aspectByUser: AppSettingsController.instance.aspectByUser.value,
        videoWidth: player.state.width?.toDouble(),
        videoHeight: player.state.height?.toDouble(),
      );

  /// 视频尺寸监听（换线路/清晰度导致比例变化）
  StreamSubscription<int?>? _pipWidthSub;
  StreamSubscription<int?>? _pipHeightSub;
  Timer? _pipDebounce;

  void _bindPipAspectListener() {
    _unbindPipAspectListener();
    _pipWidthSub = player.stream.width.listen((_) => _onVideoSizeChanged());
    _pipHeightSub = player.stream.height.listen((_) => _onVideoSizeChanged());
  }

  void _unbindPipAspectListener() {
    _pipWidthSub?.cancel();
    _pipHeightSub?.cancel();
    _pipWidthSub = null;
    _pipHeightSub = null;
    _pipDebounce?.cancel();
    _pipDebounce = null;
  }

  /// 视频比例变化：300ms 去抖后重新施加锁定（保持当前外框宽，按新比例重算外框高）。
  void _onVideoSizeChanged() {
    if (!WindowService.instance.pipAspectLocked) return;
    _pipDebounce?.cancel();
    _pipDebounce = Timer(const Duration(milliseconds: 300), () {
      WindowService.instance.reapplyPipAspect(_currentDisplayAspect());
    });
  }

  ///小窗模式()
  void enterSmallWindow() async {
    if (multiPlayActive) {
      // 多路没有单一宽高比可锁，小窗语义不成立；四格同时改窗口尺寸/置顶只会互相打架。
      SmartDialog.showToast("多开播放中不支持小窗，请先关掉其余几路");
      return;
    }
    if (!(Platform.isAndroid || Platform.isIOS)) {
      final wasFullScreen = fullScreenState.value;
      // 还原点在离开窗口态那一刻采（全屏或小窗），退出时消费。
      await _captureNormalGeometry();
      fullScreenState.value = true;
      smallWindowState.value = true;
      // 进入小窗会自动恢复默认弹幕大小
      // 从 OS 全屏进小窗必须先退全屏：`setFullScreen(true)` 期间 setSize 会被
      // 全屏的窗口样式吃掉，收不成小窗；最大化态同理会顶住目标尺寸。
      if (wasFullScreen && _osFullScreenApplied) {
        await windowManager.setFullScreen(false);
      }
      _osFullScreenApplied = false;
      // 判据取采集到的 windowMaxState 而不是 wasFullScreen：
      // 「最大化 → 直接进小窗」全程没经过全屏，但最大化窗口同样会被工作区顶住
      // 目标尺寸，setSize 收不成小窗。
      // 必须排在退 OS 全屏之后：Windows 上 setFullScreen(false) 会自行回弹到进全屏前
      // 的摆放（可能就是最大化态），先 unmaximize 会被它再顶回去。
      if (windowMaxState.value) {
        await windowManager.unmaximize();
      }
      // WHY：isPIP 要晚于上面两次 OS 窗口操作再置位。退全屏 / 取消最大化会派发
      // onWindowResized/onWindowMoved，WindowService.windowStateChanged 只要看到
      // isPIP 为真，就把那一刻「回落中的窗口外框」（典型 1280×720）连同位置写进
      // 小窗记忆偏好 windowPipWidth/Height/X/Y；而本次真正读这几项是在下面
      // setTitleBarStyle / applyPipAspect 的 await 之后，竞速结果多半是偏好已被写脏，
      // 于是小窗按窗口尺寸开成 oversized，且脏值持久化，之后不经全屏进小窗也会开大。
      // 反过来，从这里开始的 setTitleBarStyle(hidden)/applyPipAspect/setSize 期间
      // isPIP 必须为真——那几次落盘的才是真正该记的小窗几何。
      WindowService.instance.isPIP = smallWindowState.value;
      Log.d(
        'last_window_size:${_lastWindowSize?.width}__${_lastWindowSize?.height}',
      );
      Log.d(
        'last_window_position:${_lastWindowPosition?.dx}__${_lastWindowPosition?.dy}',
      );
      // 翻转 Q5：必须先 await 让平台侧「隐藏标题栏」样式就绪，随后 measureFrameInsets
      // 才能采到隐藏态的真实客户区（win32 读平台实时状态，与视图 metrics 解耦）。
      await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
      var px = AppSettingsController.instance.windowPipX.value;
      var py = AppSettingsController.instance.windowPipY.value;

      if (WindowService.instance.pipAspectWanted) {
        // 小窗锁定画面比例：先施加约束（含归一化尺寸），后设位置。
        // 次序铁律：先约束、后设尺寸（applyPipAspect 内部完成）。
        await WindowService.instance.applyPipAspect(_currentDisplayAspect());
        windowManager.setPosition(Offset(px, py));
        _bindPipAspectListener();
      } else {
        // 未开启比例锁定时，按记忆小窗尺寸恢复（按视频横竖比对调宽高）
        // 与锁定分支同理「先降下限、后设尺寸」，普通态 436 下限会顶大记忆尺寸
        await WindowService.instance.setPipFloorMinimumSize();
        var width = player.state.width ?? 16;
        var height = player.state.height ?? 9;
        var pWidth = AppSettingsController.instance.windowPipWidth.value;
        var pHeight = AppSettingsController.instance.windowPipHeight.value;
        // 横屏还是竖屏
        if (height < width) {
          windowManager.setSize(Size(pWidth, pHeight));
        } else {
          windowManager.setSize(Size(pHeight, pWidth));
        }
        windowManager.setPosition(Offset(px, py));
      }

      windowManager.setAlwaysOnTop(true);
    }
  }

  ///退出小窗模式()
  Future<void> exitSmallWindow() async {
    if (!(Platform.isAndroid || Platform.isIOS)) {
      fullScreenState.value = false;
      smallWindowState.value = false;
      WindowService.instance.isPIP = smallWindowState.value;
      // 先释放约束，后恢复尺寸/位置（次序铁律）
      if (WindowService.instance.pipAspectLocked) {
        await WindowService.instance.releasePipAspect();
      }
      await WindowService.instance.restoreNormalMinimumSize();
      _unbindPipAspectListener();
      windowManager.setTitleBarStyle(TitleBarStyle.normal);
      if (_lastWindowSize != null) {
        windowManager.setSize(_lastWindowSize!);
      }
      if (_lastWindowPosition != null) {
        windowManager.setPosition(_lastWindowPosition!);
      }
      // 进小窗前是最大化：先铺回还原态矩形、再重新最大化（与 exitFull 的最大化臂同一
      // 口径）。次序不能反——SC_MAXIMIZE 会把当前矩形记成系统的还原记忆，直接从 PiP
      // 小尺寸最大化的话，下次取消最大化会落回小窗尺寸。
      if (_lastWindowMaximized) {
        await windowManager.maximize();
      }
      windowManager.setAlwaysOnTop(false);
      _consumeNormalGeometry();
      //windowManager.setAlignment(Alignment.center);
    }
  }

  /// 设置横屏
  Future setLandscapeOrientation() async {
    if (await beforeIOS16()) {
      AutoOrientation.landscapeAutoMode();
    } else {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
  }

  /// 设置竖屏
  Future setPortraitOrientation() async {
    if (await beforeIOS16()) {
      AutoOrientation.portraitAutoMode();
    } else {
      await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
  }

  /// 是否是IOS16以下
  Future<bool> beforeIOS16() async {
    if (Platform.isIOS) {
      var info = await deviceInfo.iosInfo;
      var version = info.systemVersion;
      var versionInt = int.tryParse(version.split('.').first) ?? 0;
      return versionInt < 16;
    } else {
      return false;
    }
  }

  Future saveScreenshot() async {
    final imageSaver = ImageGallerySaver();
    try {
      SmartDialog.showLoading(msg: "正在保存截图");
      //检查相册权限,仅iOS需要
      var permission = await Utils.checkPhotoPermission();
      if (!permission) {
        M3EHaptics.warning();
        SmartDialog.showToast("没有相册权限");
        SmartDialog.dismiss(status: SmartStatus.loading);
        return;
      }

      var imageData = await player.screenshot();
      if (imageData == null) {
        M3EHaptics.error();
        SmartDialog.showToast("截图失败,数据为空");
        SmartDialog.dismiss(status: SmartStatus.loading);
        return;
      }

      if (Platform.isIOS || Platform.isAndroid) {
        await imageSaver.saveImage(imageData);
        M3EHaptics.success();
        SmartDialog.showToast("已保存截图至相册");
      } else {
        //全屏下先退出全屏，避免原生文件对话框被全屏窗口遮挡
        if (fullScreenState.value) {
          exitFull();
        }
        //选择保存文件夹
        var path = await FilePicker.saveFile(
          allowedExtensions: ["jpg"],
          type: FileType.image,
          fileName: "${DateTime.now().millisecondsSinceEpoch}.jpg",
        );
        if (path == null) {
          SmartDialog.showToast("取消保存");
          SmartDialog.dismiss(status: SmartStatus.loading);
          return;
        }
        var file = File(path);
        await file.writeAsBytes(imageData);
        M3EHaptics.success();
        SmartDialog.showToast("已保存截图至${file.path}");
      }
    } catch (e) {
      Log.logPrint(e);
      M3EHaptics.error();
      SmartDialog.showToast("截图失败");
    } finally {
      SmartDialog.dismiss(status: SmartStatus.loading);
    }
  }

  /// 开启小窗播放前弹幕状态
  bool danmakuStateBeforePIP = false;

  Future enablePIP() async {
    if (!Platform.isAndroid) {
      return;
    }
    if (multiPlayActive) {
      // Android 的 PiP 只认一路纹理（`live_room_page.dart` 的 `PiPSwitcher`
      // 在启用态直接换成单画面 `buildMediaPlayer()`），多开下进 PiP 等于把另外
      // 几路悄悄扔掉却还在解码出声。与桌面 `enterSmallWindow` 同一口径拒绝。
      SmartDialog.showToast("多开播放中不支持小窗，请先关掉其余几路");
      return;
    }
    if (await pip.isPipAvailable == false) {
      SmartDialog.showToast("设备不支持小窗播放");
      return;
    }
    danmakuStateBeforePIP = showDanmakuState.value;
    //关闭并清除弹幕
    if (AppSettingsController.instance.pipHideDanmu.value && danmakuStateBeforePIP) {
      showDanmakuState.value = false;
    }
    danmakuController?.clear();
    //关闭控制器
    showControlsState.value = false;

    //监听事件
    var width = player.state.width ?? 0;
    var height = player.state.height ?? 0;
    Rational ratio = const Rational.landscape();
    if (height > width) {
      ratio = const Rational.vertical();
    } else {
      ratio = const Rational.landscape();
    }
    await pip.enable(ImmediatePiP(aspectRatio: ratio));

    _pipSubscription ??= pip.pipStatusStream.listen((event) {
      if (event == PiPStatus.disabled) {
        // 返回前台时恢复弹幕
        danmakuController?.resume();
        showDanmakuState.value = danmakuStateBeforePIP;
      }
      Log.w(event.toString());
    });
  }
}

mixin PlayerGestureControlMixin on PlayerStateMixin, PlayerMixin, PlayerSystemMixin {
  /// 单击显示/隐藏控制器
  void onTap() {
    if (showControlsState.value) {
      hideControls();
    } else {
      showControls();
    }
  }

  //桌面端操控
  void onEnter(PointerEnterEvent event) {
    if (!showControlsState.value) {
      showControls();
    }
  }

  void onExit(PointerExitEvent event) {
    if (showControlsState.value && !draggingTimeShift) {
      hideControls();
    }
  }

  void onHover(PointerHoverEvent event, BuildContext context) {
    // 小窗进入时 `fullScreenState` 同样为 true（见 `enterSmallWindow`），但它不是
    // OS 全屏——小窗/窗口化仍走边缘检测，只有真正的全屏才「任意位置都亮条带」。
    final isFullscreen = fullScreenState.value && !smallWindowState.value;
    if (isFullscreen && !showControlsState.value && !lockControlsState.value) {
      showControls();
    } else {
      // 非全屏状态保留原有的边缘检测逻辑（用于小窗/窗口化形态）
      final screenHeight = MediaQuery.of(context).size.height;
      final targetPosition = screenHeight * 0.25;
      if (event.position.dy <= targetPosition || event.position.dy >= targetPosition * 3) {
        if (!showControlsState.value) {
          showControls();
        }
      }
    }
  }

  /// 双击全屏/退出全屏
  void onDoubleTap(TapDownDetails details) {
    if (lockControlsState.value) {
      return;
    }
    if (fullScreenState.value) {
      exitFull();
    } else {
      enterFullScreen();
    }
  }

  bool verticalDragging = false;
  bool leftVerticalDrag = false;
  var _currentVolume = 0.0;
  var _currentBrightness = 1.0;
  var verStartPosition = 0.0;

  DelayedThrottle? throttle;

  /// 竖向手势开始
  void onVerticalDragStart(DragStartDetails details) async {
    if (lockControlsState.value && fullScreenState.value) {
      return;
    }
    if (AppSettingsController.instance.verticalDragLock.value) {
      return;
    }
    final dy = details.globalPosition.dy;
    // 开始位置必须是中间2/4的位置
    if (dy < Get.height * 0.25 || dy > Get.height * 0.75) {
      return;
    }

    verStartPosition = dy;
    leftVerticalDrag = details.globalPosition.dx < Get.width / 2;

    throttle = DelayedThrottle(200);

    verticalDragging = true;
    // 拖动期间由手势自己接管这块浮层（按下即显示、随手指改文本、抬起才收起）：
    // 先撤掉残留的一次性提示计时器，否则它可能在拖动中途把读数关掉。
    centerTipTimer?.cancel();
    gestureTipHeldByDrag = true;
    if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
      showGestureTip.value = true;
    }
    if (Platform.isAndroid || Platform.isIOS) {
      _currentVolume = await volumeController.getVolume();
    }
    if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
      _currentBrightness = await ScreenBrightnessPlatform.instance.application;
    }
  }

  /// 竖向手势更新
  void onVerticalDragUpdate(DragUpdateDetails e) async {
    if (lockControlsState.value && fullScreenState.value) {
      return;
    }
    // todo: lockControls 可以临时解锁，滑动结束后再次上锁，让ai来做这些简单的工作
    if (AppSettingsController.instance.verticalDragLock.value) {
      return;
    }
    if (verticalDragging == false) return;
    if (!Platform.isAndroid && !Platform.isIOS) {
      return;
    }
    //String text = "";
    //double value = 0.0;

    Log.logPrint("$verStartPosition/${e.globalPosition.dy}");

    if (leftVerticalDrag) {
      setGestureBrightness(e.globalPosition.dy);
    } else {
      setGestureVolume(e.globalPosition.dy);
    }
  }

  int lastVolume = -1; // it's ok to be -1

  void setGestureVolume(double dy) {
    double value = 0.0;
    double seek;
    if (dy > verStartPosition) {
      value = ((dy - verStartPosition) / (Get.height * 0.5));

      seek = _currentVolume - value;
      if (seek < 0) {
        seek = 0;
      }
    } else {
      value = ((dy - verStartPosition) / (Get.height * 0.5));
      seek = value.abs() + _currentVolume;
      if (seek > 1) {
        seek = 1;
      }
    }
    int volume = _convertVolume((seek * 100).round());
    if (volume == lastVolume) {
      return;
    }
    lastVolume = volume;
    // update UI outside throttle to make it more fluent
    gestureTipText.value = "音量 $volume%";
    throttle?.invoke(() async => await _realSetVolume(volume));
  }

  // 0 to 100, 5 step each
  int _convertVolume(int volume) {
    return (volume / 5).round() * 5;
  }

  Future _realSetVolume(int volume) async {
    Log.logPrint(volume);
    volumeController.setVolume(volume / 100);
  }

  void setGestureBrightness(double dy) {
    double value = 0.0;
    if (dy > verStartPosition) {
      value = ((dy - verStartPosition) / (Get.height * 0.5));

      var seek = _currentBrightness - value;
      if (seek < 0) {
        seek = 0;
      }
      ScreenBrightnessPlatform.instance.setApplicationScreenBrightness(seek);

      gestureTipText.value = "亮度 ${(seek * 100).toInt()}%";
      Log.logPrint(value);
    } else {
      value = ((dy - verStartPosition) / (Get.height * 0.5));
      var seek = value.abs() + _currentBrightness;
      if (seek > 1) {
        seek = 1;
      }

      ScreenBrightnessPlatform.instance.setApplicationScreenBrightness(seek);
      gestureTipText.value = "亮度 ${(seek * 100).toInt()}%";
      Log.logPrint(value);
    }
  }

  /// 竖向手势完成
  void onVerticalDragEnd(DragEndDetails details) async {
    // 先解除浮层接管：下面的守卫可能在拖动途中被改动后提前 return，
    // 那时如果还留着接管标记，之后所有一次性提示都会被计时器判为「不许隐藏」。
    gestureTipHeldByDrag = false;
    if (lockControlsState.value && fullScreenState.value) {
      return;
    }
    if (AppSettingsController.instance.verticalDragLock.value) {
      return;
    }
    throttle = null;
    verticalDragging = false;
    leftVerticalDrag = false;
    showGestureTip.value = false;
  }
}

class PlayerController extends BaseController
    with PlayerMixin, PlayerStateMixin, PlayerDanmakuMixin, PlayerSystemMixin, PlayerGestureControlMixin {
  @override
  void onInit() {
    initSystem();
    initStream();
    //设置音量
    applyTargetVolume();
    super.onInit();
  }

  StreamSubscription<String>? _errorSubscription;
  StreamSubscription? _completedSubscription;
  StreamSubscription? _widthSubscription;
  StreamSubscription? _heightSubscription;
  StreamSubscription? _logSubscription;
  StreamSubscription? _playingSubscription;
  StreamSubscription? _escSubscription;
  StreamSubscription? _volumeNormalizeSubscription;
  StreamSubscription? _playerMaxVolumeSubscription;
  StreamSubscription? _osdBackendSubscription;

  void initStream() {
    _errorSubscription = player.stream.error.listen((event) {
      Log.d("播放器错误：${LogSanitizer.redactText(event)}");
      // 跳过无音频输出的错误
      // Could not open/initialize audio device -> no sound.
      if (event.contains('no sound.')) {
        return;
      }
      // 单个坏分片引发的解码噪音不算播放失败：mpv 会跳过坏帧继续播，
      // 真正的会话结束由 completed(EOS) 驱动恢复（见 playback_error_policy.dart）。
      if (isDecodeNoisePlaybackError(event)) {
        return;
      }
      //SmartDialog.showToast(event);
      mediaError(event);
    });

    // 初始值单独对一次：stream 只在**变化**时推送，监听时已经处于播放态
    // （复用播放器、或订阅晚于起播）不会收到一条 true。
    playingState.value = player.state.playing && !player.state.completed;
    _playingSubscription = player.stream.playing.listen((event) {
      playingState.value = event && !player.state.completed;
      onPlayingChanged(event);
      if (event) {
        // 起播成功说明本次挂载的 af 链存活，结束「等待挂载结果」窗口。
        // 否则 pending 永久为 true，之后任何一条 af 失败日志（如流中途
        // 重建滤波链失败）都会被误判成内核缺滤镜而永久禁用均衡。
        _volumeNormalizePending = false;
        // 屏幕常亮由直播间控制器的 ScreenAwakeService 持有，播放器不直接碰。
        Log.d("Playing");
      }
    });

    _completedSubscription = player.stream.completed.listen((event) {
      if (event) {
        // EOS 后 mpv 只报 completed，`playing` 仍是 true（见 media_controls 那段
        // 注释），按钮不跟着落回「播放」就会永远停在暂停图标上。
        playingState.value = false;
        mediaEnd();
      }
    });
    _logSubscription = player.stream.log.listen((event) {
      Log.d("播放器日志：${LogSanitizer.redactText(event.toString())}");
      checkVolumeNormalizeFailed(event);
    });
    _widthSubscription = player.stream.width.listen((event) {
      Log.d(
        'width:$event  W:${(player.state.width)}  H:${(player.state.height)}',
      );
      if (player.state.width == null) {
        return;
      } else {
        // 可获取直播流size时且不为全屏模式时判断是否进入全屏模式
        isVertical.value = player.state.height! > player.state.width!;
        if (allowsWindowOps && AppSettingsController.instance.autoFullScreen.value && !fullScreenState.value) {
          enterFullScreen();
        }
      }
    });
    _heightSubscription = player.stream.height.listen((event) {
      Log.d(
        'height:$event  W:${(player.state.width)}  H:${(player.state.height)}',
      );
      isVertical.value = (player.state.height ?? 9) > (player.state.width ?? 16);
    });
    // Esc 是窗口级操作：多开时四路都订阅会让一次 Esc 在每一格上都退一次全屏
    if (allowsWindowOps) bindPageEvents();
    _volumeNormalizeSubscription = EventBus.instance.listen(
      EventBus.kVolumeNormalizeChanged,
      (event) {
        applyVolumeNormalize();
      },
    );
    _playerMaxVolumeSubscription = EventBus.instance.listen(
      EventBus.kPlayerMaxVolumeChanged,
      (event) {
        applyPlayerMaxVolume();
      },
    );
  }

  void bindPageEvents() {
    _escSubscription?.cancel();
    _escSubscription = EventBus.instance.listen(EventBus.kEscapePressed, (_) {
      if (!editingLayout.value) exitFull();
    });
    if (allowsWindowOps) {
      _osdBackendSubscription?.cancel();
      _osdBackendSubscription = EventBus.instance.listen(
        EventBus.kOSDBackendChanged,
        (event) async {
          // 换后端时给旧的收尾：切到 mpv 先关掉自绘浮层（内核缺 Lua 则回退并提示）；
          // 切回自绘则关掉 mpv 的 OSD。
          if (AppSettingsController.instance.osdBackend.value == "mpv") {
            showOSDStats.value = false;
            if (!await mpvOSDAvailable()) {
              fallbackToAppOSD(showStats: false);
            }
            return;
          }
          if (showMPVOSDStats.value) {
            showMPVOSDStats.value = false;
            if (player.platform is NativePlayer) {
              unawaited(
                (player.platform as NativePlayer).command([
                  "script-binding",
                  "stats/display-page-1-toggle",
                ]),
              );
            }
          }
        },
      );
    }
  }

  /// 窗口属于路由，接任的播放器沿用原窗口的全屏还原点。
  void inheritWindowState(PlayerController previous) {
    fullScreenState.value = previous.fullScreenState.value;
    windowMaxState.value = previous.windowMaxState.value;
    smallWindowState.value = previous.smallWindowState.value;
    if (smallWindowState.value) {
      // 小窗的系统约束和置顶属于窗口，不随被关闭的播放器释放。
      // 先转交标志，旧实例收尾时就不会再退出新实例仍在使用的窗口。
      previous.smallWindowState.value = false;
      if (WindowService.instance.pipAspectLocked) {
        _bindPipAspectListener();
      }
    }
    lockControlsState.value = previous.lockControlsState.value;
    _lastWindowPosition = previous._lastWindowPosition;
    _lastWindowSize = previous._lastWindowSize;
    _lastWindowMaximized = previous._lastWindowMaximized;
    _normalGeometryCaptured = previous._normalGeometryCaptured;
    _osFullScreenApplied = previous._osFullScreenApplied;
    bindPageEvents();
  }

  void disposeStream() {
    _errorSubscription?.cancel();
    _completedSubscription?.cancel();
    _widthSubscription?.cancel();
    _heightSubscription?.cancel();
    _logSubscription?.cancel();
    _pipSubscription?.cancel();
    _playingSubscription?.cancel();
    _escSubscription?.cancel();
    _volumeNormalizeSubscription?.cancel();
    _playerMaxVolumeSubscription?.cancel();
    _osdBackendSubscription?.cancel();
  }

  /// 播放结束（EOS）钩子，由直播间控制器覆写以执行断线自愈。
  /// 此处不释放屏幕常亮，交由 [ScreenAwakeService] 在播放终态释放。
  void mediaEnd() {}

  void onPlayingChanged(bool playing) {}

  void mediaError(String error) {
    // 播放失败只做弱网提示与自愈（宿主 mediaError 覆写）；屏幕常亮不在此处释放，
    // 重试/换线路期间用户还在看着这一路（见 ScreenAwakeService）。
  }

  /// 探测播放内核能否跑 mpv 内置 OSD（stats.lua 需要内核编入 Lua）。
  ///
  /// media_kit 的 `command()`/`setProperty()` 都丢弃 mpv 返回值，没法靠报错判断
  /// binding 是否存在。`mpv-configuration` 也不行：它是编译期 `CONFIGURATION`
  /// 宏，而 libmpv-android-video-build 为了不泄漏构建路径，用
  /// `sed "s/meson.build_options()/''/"` 把它清成了空串，于是安卓上恒为空、
  /// 被误判为「未编入 Lua」。
  ///
  /// 改用 `options/load-stats-overlay`：该选项在 mpv 的 options.c 里被
  /// `#if HAVE_LUA` 门控，没有 Lua 时属性不存在（读回空串）。它同时证明了
  /// stats.lua 的存在与 Lua 运行时可用，正是内置 OSD 的两个前提。
  /// 只认 `yes`：选项存在但值为 `no` 时 stats.lua 不会加载，script-binding
  /// 会静默失败，不能算可用。
  /// Lua 有无是编译期属性，缓存结果。
  Future<bool> mpvOSDAvailable() async {
    if (_mpvLuaSupported != null) {
      return _mpvLuaSupported!;
    }
    if (player.platform is! NativePlayer) {
      return false;
    }
    final luaOption = await (player.platform as NativePlayer).getProperty(
      'options/load-stats-overlay',
    );
    _mpvLuaSupported = luaOption == 'yes';
    return _mpvLuaSupported!;
  }

  /// mpv 内置 OSD 不可用时回退到应用自绘。
  /// 与音量均衡自愈一致：只改内存不落盘，换回带 Lua 的内核后重启即恢复。
  void fallbackToAppOSD({required bool showStats}) {
    showMPVOSDStats.value = false;
    AppSettingsController.instance.osdBackend.value = "app";
    Log.d('Stats 覆盖层：内核未编入 Lua，mpv 内置 OSD 不可用，已回退应用自绘');
    SmartDialog.showToast('mpv 内置统计面板不可用：内核未编入 Lua，已改用应用自绘');
    if (showStats) {
      showOSDStats.value = true;
    }
  }

  /// 切换 OSD 统计浮层。
  /// 后端由设置决定：应用自绘（Flutter 浮层，默认）或 mpv 内置 OSD（stats.lua）。
  void toggleOSDStats() {
    if (AppSettingsController.instance.osdBackend.value == "mpv") {
      unawaited(toggleMPVOSDStats());
      return;
    }
    showOSDStats.value = !showOSDStats.value;
  }

  Future<void> toggleMPVOSDStats() async {
    if (!await mpvOSDAvailable()) {
      fallbackToAppOSD(showStats: true);
      return;
    }
    showMPVOSDStats.value = !showMPVOSDStats.value;
    showOSDStats.value = false;
    if (player.platform is NativePlayer) {
      unawaited(
        (player.platform as NativePlayer).command([
          "script-binding",
          "stats/display-page-1-toggle",
        ]),
      );
    }
  }

  void showDebugInfo({
    bool? rightPanel,
    double? matchWidth,
    double? bottomSheetMaxHeight,
  }) {
    final ctx = Get.context;
    final useRight = rightPanel ?? (ctx != null && usesRightPanelForViewport(MediaQuery.sizeOf(ctx)));
    if (useRight) {
      Utils.showRightDialog(
        title: "播放信息",
        width: 360,
        matchWidth: matchWidth,
        child: buildDebugInfoBody(),
      );
      return;
    }
    Utils.showBottomSheet(
      title: "播放信息",
      maxHeight: bottomSheetMaxHeight,
      child: buildDebugInfoBody(),
    );
  }

  /// 「播放信息」面板本体，容器由调用方决定。
  Widget buildDebugInfoBody() {
    return Padding(
      padding: EdgeInsets.zero,
      child: ListView(
        children: [
          Obx(
            () => SettingsSwitch(
              title: "统计信息",
              subtitle: "在画面上叠加显示帧率、丢帧、缓存等播放统计",
              value: osdStatsVisible,
              onChanged: (value) => toggleOSDStats(),
            ),
          ),
          ListTile(
            title: const Text("Resolution"),
            subtitle: Text('${player.state.width}x${player.state.height}'),
            onTap: () {
              Clipboard.setData(
                ClipboardData(
                  text: "Resolution\n${player.state.width}x${player.state.height}",
                ),
              );
            },
          ),
          ListTile(
            title: const Text("VideoParams"),
            subtitle: Text(player.state.videoParams.toString()),
            onTap: () {
              Clipboard.setData(
                ClipboardData(text: "VideoParams\n${player.state.videoParams}"),
              );
            },
          ),
          ListTile(
            title: const Text("AudioParams"),
            subtitle: Text(player.state.audioParams.toString()),
            onTap: () {
              Clipboard.setData(
                ClipboardData(text: "AudioParams\n${player.state.audioParams}"),
              );
            },
          ),
          ListTile(
            title: const Text("Media"),
            subtitle: Text(player.state.playlist.toString()),
            onTap: () {
              Clipboard.setData(
                ClipboardData(text: "Media\n${player.state.playlist}"),
              );
            },
          ),
          ListTile(
            title: const Text("AudioTrack"),
            subtitle: Text(player.state.track.audio.toString()),
            onTap: () {
              Clipboard.setData(
                ClipboardData(text: "AudioTrack\n${player.state.track.audio}"),
              );
            },
          ),
          ListTile(
            title: const Text("VideoTrack"),
            subtitle: Text(player.state.track.video.toString()),
            onTap: () {
              Clipboard.setData(
                ClipboardData(text: "VideoTrack\n${player.state.track.audio}"),
              );
            },
          ),
          ListTile(
            title: const Text("AudioBitrate"),
            subtitle: Text(player.state.audioBitrate.toString()),
            onTap: () {
              Clipboard.setData(
                ClipboardData(
                  text: "AudioBitrate\n${player.state.audioBitrate}",
                ),
              );
            },
          ),
          ListTile(
            title: const Text("Volume"),
            subtitle: Text(player.state.volume.toString()),
            onTap: () {
              Clipboard.setData(
                ClipboardData(text: "Volume\n${player.state.volume}"),
              );
            },
          ),
        ],
      ),
    );
  }

  @override
  void onClose() async {
    Log.w("播放器关闭");
    centerTipTimer?.cancel();
    hideControlsTimer?.cancel();
    hideSeekTipTimer?.cancel();
    hidevolumeTimer?.cancel();
    if (smallWindowState.value) {
      await exitSmallWindow();
    }
    _unbindPipAspectListener();
    disposeStream();
    disposeDanmakuController();
    if (allowsWindowOps) await resetSystem();
    // todo: https://github.com/media-kit/media-kit/issues/1443
    // only in debug mode
    await player.dispose();
    super.onClose();
  }
}
