import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:get/get.dart';
import 'package:media_kit/media_kit.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/event_bus.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/app/utils/deep_link.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';
import 'package:simple_live_app/app/utils/permission_handler.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/app/utils/sandbox.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/models/db/follow_user_block.dart';
import 'package:simple_live_app/models/db/history.dart';
import 'package:simple_live_app/models/shortcut_binding.dart';
import 'package:simple_live_app/modules/live_room/chat_translator.dart';
import 'package:simple_live_app/modules/live_room/danmaku_content.dart';
import 'package:simple_live_app/modules/live_room/danmaku_merge_plan.dart';
import 'package:simple_live_app/modules/live_room/player/cdn_auto_optimizer.dart';
import 'package:simple_live_app/modules/live_room/player/cdn_optimization_policy.dart';
import 'package:simple_live_app/modules/live_room/player/danmaku_emoticon.dart';
import 'package:simple_live_app/modules/live_room/player/live_time_shift.dart';
import 'package:simple_live_app/modules/live_room/player/playback_http_headers.dart';
import 'package:simple_live_app/modules/live_room/player/mpv_time_shift.dart';
import 'package:simple_live_app/modules/live_room/player/player_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_surfaces.dart';
import 'package:simple_live_app/modules/live_room/player/player_quality_line_view.dart';
import 'package:simple_live_app/modules/live_room/player/recording_ui.dart';
import 'package:simple_live_app/modules/live_room/player/recovery_coalescer.dart';
import 'package:simple_live_app/modules/live_room/player/player_shortcut_dismiss.dart';
import 'package:simple_live_app/modules/live_room/multi_play/multi_play_session.dart';
import 'package:simple_live_app/modules/live_room/multi_play/multi_play_volume.dart';
import 'package:simple_live_app/modules/settings/danmu_settings_page.dart';
import 'package:simple_live_app/routes/app_navigation.dart';
import 'package:simple_live_app/routes/live_room_route_args.dart';
import 'package:simple_live_app/services/cdn/cdn_pool_service.dart';
import 'package:simple_live_app/services/cdn_health_cache.dart';
import 'package:simple_live_app/services/cdn_order_cache.dart';
import 'package:simple_live_app/services/cdn_score_cache.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/follow_block_service.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/history_service.dart';
import 'package:simple_live_app/services/live_room_prefetch.dart';
import 'package:simple_live_app/services/proxy/proxy_service.dart';
import 'package:simple_live_app/services/playback/live_playback_audio_handler.dart';
import 'package:simple_live_app/services/playback/live_playback_target.dart';
import 'package:simple_live_app/services/playback/system_playback_hud.dart';
import 'package:simple_live_app/services/recording/recording_backend.dart';
import 'package:simple_live_app/services/recording/recording_models.dart';
import 'package:simple_live_app/services/recording/recording_service.dart';
import 'package:simple_live_app/services/screen_awake_service.dart';
import 'package:simple_live_app/services/stream_relay/stream_relay_service.dart';
import 'package:simple_live_app/widgets/desktop_refresh_button.dart';
import 'package:simple_live_app/widgets/follow_user_item.dart';
import 'package:simple_live_app/widgets/prism_refresh_view.dart';
import 'package:simple_live_app/widgets/settings/settings_switch.dart';
import 'package:livecore/livecore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:url_launcher/url_launcher_string.dart';

/// 起播**之后**多久开始后台探测 CDN 时延。
///
/// 起播瞬间探测会和播放器抢带宽、把首帧推后，所以必须等画面出来再测；
/// 结果只用于**下一次**切台，不阻塞本次。
const Duration kCdnWarmupDelay = Duration(seconds: 3);

/// 后台探测的单线预算（毫秒）。此时不在起播关键路径上，可以给得宽一些。
const int kCdnWarmupBudgetMs = 1200;

/// 首帧之后多久开始预取相邻房间。
///
/// 取 1s：首帧已稳定、不会和播放器抢首包；再晚（2s）的话，抖音这类详情要
/// 1.8~2s 的平台，预取还没取完用户就已经切走了（实测 3 轮里第 1 轮全未命中）。
const Duration kPrefetchDelay = Duration(seconds: 1);

class LiveRoomController extends PlayerController with WidgetsBindingObserver implements LivePlaybackTarget {
  final Site pSite;
  final String pRoomId;
  late LiveDanmaku liveDanmaku;
  late DanmakuMask rustDanmakuMask;

  List<LiveMessage> danmakuBuffer = [];
  Timer? danmakuTimer;
  bool _isProcessingBuffer = false;

  /// 合并模式展示项：key = Rust 归一化文本 -> 聊天区那条消息（原地更新「×N」）。
  /// 与 [danmakuBuffer] 同一生命周期，换台时清空。
  final Map<String, _DanmakuMergeEntry> _mergeEntries = {};

  /// 聊天区翻译协调器（按消息对象身份缓存译文状态，不改动 `livecore`）。
  late final RoomChatTranslator chatTranslator = RoomChatTranslator(
    siteProvider: () => site,
    isFocusedProvider: () => !multiPlay.isActive || multiPlay.focused == this,
    isMessageAlive: (msg) => messages.contains(msg),
    onTranslationExpanded: () {
      if (!disableAutoScroll.value) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => chatScrollToBottom(),
        );
      }
    },
  );

  Worker? _chatTranslateLangWorker;
  Worker? _chatTranslateModelWorker;
  StreamSubscription<dynamic>? _proxyChangedSub;

  bool get isChatAutoTranslateActive => chatTranslator.isAutoTranslateActive;

  bool toggleChatAutoTranslate() => chatTranslator.toggleAutoTranslate(recentMessages: messages);

  Future<void> translateChatMessage(LiveMessage msg) => chatTranslator.translateManually(msg);

  void hideChatTranslation(LiveMessage msg) => chatTranslator.hideTranslation(msg);

  /// 页面职责随首格转移，tileId 和播放器实例始终不变。
  bool isSecondaryTile;
  int tileSlot;

  /// 批量入口预载的其余几路（不含自己）。只有主格会消费它。
  final List<LiveRoomTarget> together;

  LiveRoomController({
    required this.pSite,
    required this.pRoomId,
    this.isSecondaryTile = false,
    this.tileSlot = 0,
    this.together = const [],
  }) {
    rxSite = pSite.obs;
    rxRoomId = pRoomId.obs;
    liveDanmaku = site.liveSite.getDanmaku();
    // 抖音应该默认是竖屏的
    if (site.id == "douyin") {
      isVertical.value = true;
    }
  }

  /// 历史记录 / 关注记录的 id。
  String get historyId => "${site.id}_$roomId";

  /// 每格的身份编号：只用于 GetX 的注册 tag 与网格 key，**与房间无关**。
  ///
  /// 全局单调 + `late final` 懒分配：首次访问取号、之后永不变。
  /// 不能用 [historyId] 派生——换台（[resetRoom]）会改掉它的值，而实例仍注册在旧
  /// tag 下，`Get.delete` 会静默返回 false，那一格的播放器与弹幕 WS 就泄漏了
  /// （而且还在出声），连关掉直播间页都回收不了。
  static int _tileSeq = 0;
  late final int tileId = ++_tileSeq;

  /// 所有播放实例均带 tag，路由绑定独立的会话。
  String get getxTag => "multi_tile_$tileId";

  @override
  bool get multiPlayActive => multiPlay.isActive;

  @override
  bool get allowsWindowOps => !isSecondaryTile;

  @override
  TimeShiftOptions? get timeShiftOptions {
    if (isSecondaryTile || !playbackIsLive || !Get.isRegistered<AppSettingsController>()) return null;
    final settings = AppSettingsController.instance;
    if (!settings.timeShiftEnabled.value) return null;
    return (
      seconds: settings.timeShiftSeconds.value,
      budgetMiB: settings.timeShiftMiB.value,
    );
  }

  late final timeShift = LiveTimeShiftController(
    read: () => _mediaReleased ? null : readTimeShiftCache(player.platform as NativePlayer),
    seek: (seconds) => player.seek(
      Duration(
        microseconds: (seconds * Duration.microsecondsPerSecond).round(),
      ),
    ),
    reopen: () => setPlayer(reopen: true),
    play: playbackPlay,
    tip: showCenterTip,
    onDrag: setDraggingTimeShift,
    clearDanmaku: () => danmakuController?.clear(),
    isSeekBlocked: () => _blocksPauseOrSeekForRecording,
    onSeekBlocked: () => showCenterTip('录制期间无法回看，请先停止并保存'),
  );

  @override
  bool get hideLiveDanmaku => !isSecondaryTile && timeShift.behind;

  @override
  void onPlayingChanged(bool playing) {
    if (!isSecondaryTile) {
      timeShift.playingChanged(playing);
    }
    _handleRecordingPlayingChanged(playing);
  }

  // ------------------------------------------------------------------ 直播录制

  bool _superChatHistoryLoaded = false;

  RecordingService? get _recordingService => Get.isRegistered<RecordingService>() ? RecordingService.instance : null;

  bool get _isRecordingThisTile => _recordingService?.isRecordingTile(tileId) ?? false;

  bool get _blocksPauseOrSeekForRecording => _recordingService?.blocksPauseOrSeekForTile(tileId) ?? false;

  RecordingStreamKind get _currentStreamKind {
    final idx = currentLineIndex;
    final url = (idx >= 0 && idx < playUrls.length) ? playUrls[idx] : null;
    final label = (idx >= 0 && idx < playUrls.length) ? lineKindLabel(idx) : null;
    return RecordingStreamKind.infer(url: url, kindLabel: label);
  }

  /// 点击「录制」动作入口：互斥检测 → 首次询问 → 开始或打开当前录制控制面板。
  Future<void> toggleRecording({BuildContext? context}) async {
    final service = _recordingService;
    if (service == null || _mediaReleased) return;

    if (service.isActive) {
      if (service.isRecordingTile(tileId)) {
        showRecordingControlPanel(controller: this, context: context);
        return;
      }
      final active = service.activeTarget;
      if (active != null) {
        final slotIdx = multiPlay.slots.indexWhere(
          (t) => t.tileId == active.tileId,
        );
        final shouldLocate = await showRecordingBusyDialog(
          target: active,
          elapsed: service.snapshot.value.elapsed,
          canLocate: slotIdx >= 0,
        );
        if (shouldLocate && slotIdx >= 0) {
          multiPlay.focusSlot(slotIdx);
        }
      }
      return;
    }

    final d = detail.value;
    final isRealLive = d != null && d.status && !d.isRecord;
    if (!isRealLive) {
      AppOverlay.showToast('仅支持在真实开播的直播间开始录制（轮播录像暂不支持）');
      return;
    }
    if (!playbackPlaying) {
      AppOverlay.showToast('当前未在实时播放，请先恢复播放后再开始录制');
      return;
    }
    if (timeShift.behind || timeShift.interacting) {
      AppOverlay.showToast('当前正在回看或拖动进度，请先回到直播点后再开始录制');
      return;
    }

    final settings = AppSettingsController.instance;
    var mode = RecordingContentMode.fromStorageValue(
      settings.recordingContentMode.value,
    );
    if (mode == null) {
      final ctx = AppRouter.maybeContext;
      if (ctx == null) return;
      final targetDir = await service.storage.resolveBaseDirectory(
        settings.recordingDirectory.value,
      );
      if (!ctx.mounted) return;
      mode = await showRecordingStartChoiceDialog(
        context: ctx,
        roomTitle: d.title,
        anchorName: d.userName.isNotEmpty ? d.userName : roomId,
        qualityLabel: currentQualityInfo.value,
        targetDirectory: targetDir,
      );
      if (mode == null) {
        // 取消：不创建文件，不记住选择。
        return;
      }
      if (_mediaReleased) {
        return;
      }
      settings.setRecordingContentMode(mode.storageValue);
    }

    final customDir = settings.recordingDirectory.value.trim();
    if (Platform.isAndroid && customDir.isNotEmpty) {
      final check = await service.storage.ensureDirectoryWritableWithPermission(
        customDir,
        requestPermission: Utils.checkStorgePermission,
      );
      if (_mediaReleased) {
        return;
      }
      if (!check.ok) {
        if (!check.permissionDenied) {
          AppOverlay.showToast(check.error ?? '保存目录不可写');
        }
        return;
      }
    }

    showCenterTip('正在准备录制…');
    final result = await service.startRecording(
      RecordingStartRequest(
        tileId: tileId,
        siteId: site.id,
        siteName: site.name,
        roomId: roomId,
        roomTitle: d.title,
        anchorName: d.userName,
        qualityLabel: currentQualityInfo.value,
        streamKind: _currentStreamKind,
        isLive: d.status,
        isRecord: d.isRecord,
        isPaused: !playbackPlaying,
        isBehindLive: timeShift.behind,
        isSeekingOrDragging: timeShift.interacting,
        contentMode: mode,
        customOutputDirectory: settings.recordingDirectory.value,
        createBackend: () => MpvRecordingBackend(player),
      ),
    );
    if (result.ok) {
      showCenterTip('已开始录制（${result.container?.label ?? "MKV"}）');
    } else if (result.outcome != RecordingStartOutcome.cancelled) {
      AppOverlay.showToast(result.message ?? '无法开始录制');
    }
  }

  /// 退出、关闭或换台前的统一确认：取消返回 false，保留原状。
  Future<bool> confirmStopRecordingIfActive({
    String reasonHint = '离开或切换前需要停止录制并保存当前分段。',
    RecordingStopReason stopReason = RecordingStopReason.userStopped,
  }) async {
    final service = _recordingService;
    if (service == null || !service.isActive) return true;
    final snap = service.snapshot.value;
    final anchor = snap.target?.displayAnchor ?? detail.value?.userName ?? roomId;
    final confirmed = await showRecordingStopConfirmDialog(
      anchorName: anchor,
      elapsed: snap.elapsed,
      reasonHint: reasonHint,
    );
    if (!confirmed) return false;
    await service.stopRecording(reason: stopReason);
    return true;
  }

  /// 带录制确认的换台入口。
  Future<void> confirmAndResetRoom(Site site, String roomId) async {
    if (this.site == site && this.roomId == roomId) return;
    if (_isRecordingThisTile) {
      final ok = await confirmStopRecordingIfActive(
        reasonHint: '切换房间前需要停止录制并保存当前分段。',
        stopReason: RecordingStopReason.roomSwitched,
      );
      if (!ok || _mediaReleased) return;
    }
    resetRoom(site, roomId);
  }

  void _handleRecordingPlayingChanged(bool playing) {
    final service = _recordingService;
    if (service == null || !service.isRecordingTile(tileId)) return;
    final d = detail.value;
    if (playing && !player.state.completed) {
      unawaited(
        service.onPlaybackReady(
          tileId: tileId,
          siteId: site.id,
          roomId: roomId,
          isLive: d?.status ?? liveStatus.value,
          isRecord: d?.isRecord ?? false,
          isPaused: false,
          streamKind: _currentStreamKind,
          qualityLabel: currentQualityInfo.value,
        ),
      );
    } else if (!playing && service.state == RecordingState.recording) {
      // 播放因自动暂停或系统中断停止：先尽力封存当前段，恢复实时播放后再续段。
      unawaited(
        service.onStreamInterrupted(tileId: tileId, confirmedOffline: false),
      );
    }
  }

  bool _passesDanmakuShield(String text, {String? userName}) {
    for (final keyword in AppSettingsController.instance.shieldList) {
      Pattern? pattern;
      if (Utils.isRegexFormat(keyword)) {
        try {
          pattern = RegExp(Utils.removeRegexFormat(keyword));
        } catch (e) {
          Log.d("关键词：$keyword 正则格式错误");
        }
      } else {
        pattern = keyword;
      }
      if (pattern != null && text.contains(pattern)) {
        Log.d("关键词屏蔽命中（全局）");
        return false;
      }
    }

    final block = followUserBlock.value;
    if (block != null) {
      for (final keyword in block.blockWords) {
        Pattern? pattern;
        if (Utils.isRegexFormat(keyword)) {
          try {
            pattern = RegExp(Utils.removeRegexFormat(keyword));
          } catch (e) {
            Log.d("关键词：$keyword 正则格式错误");
          }
        } else {
          pattern = keyword;
        }
        if (pattern != null && text.contains(pattern)) {
          Log.d("关键词屏蔽命中（${site.id}_$roomId）");
          return false;
        }
      }
      if (userName != null && block.blockAccounts.any((item) => item.name == userName)) {
        return false;
      }
    }
    return true;
  }

  void _startTimeShift(int generation) {
    final options = appliedTimeShift;
    if (options != null &&
        !_mediaReleased &&
        !_playbackFailureFinalized &&
        generation == _playbackSelectionGeneration) {
      timeShift.start(options.seconds);
    }
  }

  /// 聊天面板是否展开（横屏为右侧侧栏，竖屏为视频下方聊天区）。
  ///
  /// 页面级、会话内、不落盘：这是「这一场想不想看聊天」的临时选择，按房间记住反而
  /// 会让下次进来莫名其妙少一块面板。横竖屏切换时沿用同一状态。
  final RxBool sidebarVisible = true.obs;

  void toggleSidebar() => sidebarVisible.value = !sidebarVisible.value;

  /// 这一路相对基准音量的系数（0~1）。1 = 按焦点（及可选压低）规则算出来的值，0 = 静音。
  ///
  /// 格子底栏的音量按钮改的就是它：点一下在 0 与上次的值之间切换，悬停滑条可细调。
  /// 让用户能对「这一路」做细调（两路都听得见时把吵的那路再压低；或从静音慢慢加上来）。
  /// 它是**多开会话**里的临时倍率，单画面（`!multiPlay.isActive`）的音量权威只剩
  /// 总音量：退出多开时由 `MultiPlaySession._dropTile` 复位为 1，否则主格带着
  /// 系数 0 回到单画面，而单画面音量颗绑的是总音量，点不出声音。
  final RxDouble volumeFactor = 1.0.obs;

  /// 这一格的画面尺寸覆盖值；null ＝跟随全局设置。
  ///
  /// 会话级、不落盘：格子是临时身份（换台会换房间、关一格就散），存下来下一次
  /// 对不上号反而更困惑。新加入的一路继承全局设置。
  /// 自定义比例的宽:高仍然是全局值，按格只覆盖模式。
  final RxnInt scaleModeOverride = RxnInt();

  int get effectiveScaleMode => scaleModeOverride.value ?? AppSettingsController.instance.scaleMode.value;

  @override
  int effectiveScaleModeForFit() => effectiveScaleMode;

  /// 由格子的画面尺寸菜单调用：改完立刻下发到这一格的 `Video`。
  void setTileScaleMode(int mode) {
    scaleModeOverride.value = mode;
    updateScaleMode();
  }

  /// 画面尺寸的档数（与 [buildScaleModeRadioList] 的六行一一对应）。
  static const int kScaleModeCount = 6;

  /// 某一档的显示名：循环读数、tooltip 与弹层标题共用，不各写一份。
  static String scaleModeLabel(int mode) => switch (mode) {
        1 => "拉伸",
        2 => "铺满",
        3 => "16:9",
        4 => "4:3",
        5 => "自定义",
        _ => "适应",
      };

  /// 写入一档画面尺寸。
  ///
  /// 多开时按格写覆盖值，单画面写全局并清掉本格的会话覆盖——与弹层列表原来
  /// 那段逻辑逐字同源；OSD 的单击循环也走这里，两条入口不会写出两种结果。
  void setScaleModeValue(int mode) {
    if (multiPlay.isActive) {
      setTileScaleMode(mode);
      return;
    }
    // 从多开退回单画面时本格可能还留着会话期的覆盖值：既然这次写的是
    // 全局设置，就把它一并清掉，否则本格有效值仍被覆盖值主导，
    // 单选钮点完会跳回旧值。
    scaleModeOverride.value = null;
    AppSettingsController.instance.setScaleMode(mode);
    updateScaleMode();
  }

  /// OSD 上的画面尺寸：单击在六档里循环到下一档，并在画面中央给出读数。
  ///
  /// 长按展开完整列表那条入口由 renderer 接到 [buildScaleModeRadioList]。
  void cycleScaleMode() {
    final next = (effectiveScaleMode + 1) % kScaleModeCount;
    setScaleModeValue(next);
    showCenterTip("画面尺寸：${scaleModeLabel(next)}");
  }

  /// 静音前的系数，取消静音时还原。
  double _factorBeforeMute = 1.0;

  /// 本路系数是否在 0（静音）。只描述格子宿主绑定的那个量；
  /// 单播放的总音量静音在 `VolumeTarget.toggleMute` 的 master 分支，写的是总音量。
  bool get muted => volumeFactor.value <= 0.001;

  void toggleMute() {
    if (muted) {
      volumeFactor.value = _factorBeforeMute > 0.001 ? _factorBeforeMute : 1.0;
    } else {
      _factorBeforeMute = volumeFactor.value;
      volumeFactor.value = 0;
    }
    applyTargetVolume();
  }

  /// 滚轮微调这一路的音量系数（[delta] 如 ±0.05）。
  void nudgeVolumeFactor(double delta) {
    final next = (volumeFactor.value + delta).clamp(0.0, 1.0);
    if (next == volumeFactor.value) {
      return;
    }
    volumeFactor.value = next;
    if (next > 0.001) {
      _factorBeforeMute = next;
    }
    applyTargetVolume();
  }

  /// 本路此刻该给多大音量：见 `resolveTileVolume`。
  @override
  double resolveTargetVolume() {
    final settings = AppSettingsController.instance;
    return resolveTileVolume(
      master: settings.playerVolume.value,
      duckEnabled: settings.multiPlayDuckEnabled.value,
      duckRatio: settings.multiPlayDuckVolume.value,
      factor: volumeFactor.value,
      focused: !multiPlay.isActive || multiPlay.focused == this,
    );
  }

  @override
  String get playerTitle => isSecondaryTile ? "Golive Player · 第${tileSlot + 1}路" : "Golive Player";

  /// 副格用设置项压低缓存上限：四路各 32MiB 起步对弱机不友好。
  ///
  /// 注意 `Player` 只构造一次，改了设置要重进直播间才生效。
  @override
  int get playerBufferSize => isSecondaryTile
      ? AppSettingsController.instance.multiPlayTileBufferSize.value * 1024 * 1024
      : super.playerBufferSize;

  /// Twitch 的 mpv 前向预读秒数（`cache-secs`）。
  ///
  /// 依据是**外部事实**：Twitch 的 HLS 按 2 秒切片（分片时长是平台投放配置，
  /// 本仓库不可验证），1 秒预读连一个完整分片都覆盖不住；取 4 ≈ 2 个分片，
  /// 在降低画面与弹幕延迟和基本容错之间折中。
  ///
  /// 代价必须写明白：mpv 对直播会尽量维持 `cache-secs` 的前向水位，
  /// 这 4 秒**直接变成画面延迟**（相对其他站点 1/3 秒略高），弱网抖动时
  /// 可能比 10 秒更容易触发缓冲。
  static const int kTwitchPlayerCacheSecs = 4;

  @override
  int resolvePlayerCacheSecs(bool doubleBuffering) {
    if (site.id == Constant.kTwitch) {
      return kTwitchPlayerCacheSecs;
    }
    return super.resolvePlayerCacheSecs(doubleBuffering);
  }

  /// 页面各区块要跟随的那一路：多开时是聚焦格，单画面时就是自己。
  ///
  /// 页面里读「当前房间」的地方都走这个 getter。因为里面读了 focusedSlot，
  /// `Obx` 会自动订阅它，切焦点时聊天区自己重建，不需要手动 update。
  LiveRoomController get focused => multiPlay.focused;

  MultiPlaySession? _hostSession;

  /// 我归属的多开会话。
  ///
  /// 主格惰性建自己那份；副格由 [MultiPlaySession.addRoom] 回填成页面主格那个。
  /// 必须回填：副格若查自己那份「单人会话」，`isActive` 恒为 false，音量判定就会
  /// 得出「没在多开」的结论——结果开了压低时副格不被压低而主格会，两路音量在
  /// 「一样大」和「差 10dB」之间随焦点乱跳。
  MultiPlaySession get multiPlay => _hostSession ??= MultiPlaySession(this);

  /// 由会话在创建副格时回填归属。
  void attachHostSession(MultiPlaySession session) {
    _hostSession = session;
  }

  late Rx<Site> rxSite;
  Site get site => rxSite.value;
  late Rx<String> rxRoomId;
  String get roomId => rxRoomId.value;

  Rx<LiveRoomDetail?> detail = Rx<LiveRoomDetail?>(null);
  var online = 0.obs;
  var followed = false.obs;
  var liveStatus = false.obs;
  RxList<LiveSuperChatMessage> superChats = RxList<LiveSuperChatMessage>();

  /// 滚动控制
  final ScrollController scrollController = ScrollController();

  /// 聊天信息
  RxList<LiveMessage> messages = RxList<LiveMessage>();

  /// 当前直播间屏蔽项
  Rx<FollowUserBlock?> followUserBlock = Rx<FollowUserBlock?>(null);

  /// 清晰度数据
  RxList<LivePlayQuality> qualities = RxList<LivePlayQuality>();

  /// 当前清晰度
  var currentQuality = -1;
  var currentQualityInfo = "".obs;

  /// 线路数据
  RxList<String> playUrls = RxList<String>();

  /// 结构化线路（与 [playUrls] 一一对应）：容器类型 / CDN 主机 / 平台标记。
  ///
  /// 由 core 的 `play::rank*` 产出，只重排不丢弃；`originIndex` 记录平台原始顺序。
  List<LivePlayLine> playLines = const [];

  /// 起播时确定的主机顺序：续流按它重排，保证「第 N 条线路」仍指向同一条 CDN。
  List<String> _lineHostOrder = const [];

  /// 本次加载的缓存键房间号（进入时的值，不随抖音重写变化）。
  String _cacheRoomId = "";

  /// 下发给播放器的地址（与 [playUrls] 一一对应）。
  ///
  /// 斗鱼的直链带 300 秒硬寿命，由 [buildPlayerUrls] 替换为本地续流中转地址，
  /// 播放器实际拉的是中转流；[playUrls] 始终保留真实直链，供线路列表展示与
  /// 复制链接使用。
  List<String> playerUrls = [];

  /// 每条线路的续流上下文（与 [playUrls] 一一对应），平台不支持续流时为 null。
  ///
  /// 与 DTV 同构：这里只登记「房间 + 清晰度 + 线路 + 取流入口」，中转到期时
  /// 自己调 core 重新取流。Rust 化后 core 不再产出 `LivePlayUrl.renewers`（O-7）。
  List<StreamRenewContext>? _playUrlRenewContexts;

  /// 本控制器登记的续流会话（本地中转地址），换流与销毁时统一回收。
  final List<String> _relaySessions = [];

  /// 续流会话的代次：并发刷新时只认最后一次，作废的那批立即回收。
  int _relayGeneration = 0;

  /// 清晰度/线路是否可切换：仅当多于一路可选项时显示对应入口。
  bool get hasMultipleQualities => qualities.length > 1;

  bool get hasMultipleLines => playUrls.length > 1;

  /// 合并后的 OSD 文案；尚未拿到清晰度/线路信息时仍给出可辨认的标签。
  String get qualityLineLabel {
    final label = [
      currentQualityInfo.value,
      currentLineInfo.value,
    ].where((part) => part.isNotEmpty).join(' · ');
    return label.isEmpty ? '清晰度 · 线路' : label;
  }

  /// 线路列表用：容器类型标签（优先取 core 的结构化线路，回退按扩展名判断）。
  String lineKindLabel(int index) {
    if (index >= 0 && index < playLines.length) {
      return playLines[index].kindLabel;
    }
    if (index >= 0 && index < playUrls.length) {
      return playUrls[index].contains(".flv") ? "FLV" : "HLS";
    }
    return "";
  }

  /// 线路列表用：CDN 主机（未优选过时为空串）。
  String lineHost(int index) => index >= 0 && index < playLines.length ? playLines[index].host : "";

  /// 线路优选是否让 HLS 优先（当前只有抖音提供该用户偏好）。
  bool get _preferHlsForRank => site.id == Constant.kDouyin && AppSettingsController.instance.douyinHlsFirst.value;

  CdnOptimizationFlags get _cdnFlags => CdnOptimizationFlags(
        startupOptimize: AppSettingsController.instance.cdnStartupOptimize.value,
        stallAutoOptimize: AppSettingsController.instance.cdnStallAutoOptimize.value,
      );

  Map<String, String>? playHeaders;

  /// 当前线路
  var currentLineIndex = -1;
  var currentLineInfo = "".obs;

  /// 退出倒计时
  var countdown = 60.obs;

  Timer? autoExitTimer;

  /// 设置的自动关闭时间（分钟）
  var autoExitMinutes = 60.obs;

  ///是否延迟自动关闭
  var delayAutoExit = false.obs;

  /// 是否启用自动关闭
  var autoExitEnable = false.obs;

  /// 是否禁用自动滚动聊天栏
  /// - 当用户向上滚动聊天栏时，不再自动滚动
  var disableAutoScroll = false.obs;

  /// 聊天栏平滑滚底的节流窗口（见 [chatScrollToBottom]）。
  Timer? _chatScrollTimer;
  bool _chatScrollPending = false;

  /// 上滑暂停跟随后，手动滑回底部并停手时的恢复倒计时（见 [_scheduleChatFollowResume]）。
  Timer? _chatFollowResumeTimer;

  /// 已经播过入场动画的消息（按对象身份记账）。
  ///
  /// 列表项滑出屏幕会被回收，重建时不能重播；超过消息上限两倍时剔除已离场
  /// 的对象，长时观看不会无限增长。
  final Set<LiveMessage> _chatEntrancePlayed = {};

  /// 最近一次聊天列表的滚动位置。
  ///
  /// 列表挂载位置会在全屏/换布局时被整棵摘掉重建，而它没有 PageStorageKey，
  /// 新 ScrollPosition 会从 0 起；上滑看历史时用这个值把位置接回去。
  double? _lastChatScrollOffset;

  /// 是否处于后台
  var isBackground = false;

  /// 直播间加载失败
  var loadError = false.obs;
  Object? error;
  StackTrace? errorStackTrace;

  /// 可读且已脱敏的加载失败错误信息（兼容 `CoreError` 等非 `Error` 异常）。
  String? get errorMessage {
    final e = error;
    if (e == null) {
      return null;
    }
    return LogSanitizer.redactText(Log.formatError(e));
  }

  int _count = 0;

  final int _kMaxChatMessageCount = 150;

  /// 滚底动画与节流窗口都取 500ms：一个窗口恰好跑完一段动画，刷屏时
  /// 画面是连续的，而不是每来一条就打断上一次缓动从头再跑。
  static const Duration _kChatScrollDuration = Duration(milliseconds: 500);
  static const Duration _kChatScrollThrottle = Duration(milliseconds: 500);

  /// 滑到底部后静止这么久就恢复「跟随最新」，期间再滚动一次就重新计时。
  static const Duration _kChatFollowResumeDelay = Duration(seconds: 1);

  /// 「已在底部」的判定容差（逻辑像素）：吸收亚像素舍入，贴底时不会因浮点误差判成未到底。
  static const double _kChatBottomTolerance = 1.0;

  @override
  void onInit() {
    WidgetsBinding.instance.addObserver(this);
    // 播放事件 → 系统媒体控制（通知栏/锁屏/耳机键）的那条订阅。
    initMediaControls();
    // 起播即持有屏幕常亮，暂停/停止/关房/直播结束才释放（见 [ScreenAwakeService]）。
    initScreenAwake();
    // 开播状态不落库：冷启动（没恢复快照）时 liveList 是空的，直接进直播间
    // 的话「关注」页签/面板会一直空白到下一轮定时刷新。按「状态还没加载过」
    // 判断而不是「关注列表为空」—— 后者只有一条关注都没有时才成立。
    if (!FollowService.instance.statusLoaded) {
      FollowService.instance.loadData();
    }
    // 自动关闭会 exit(0) 并弹确认框，只能由页面主格管；副格跑了就是四份倒计时
    if (!isSecondaryTile) {
      initAutoExit();
    }
    // 副格的弹幕还要看「多开时显示弹幕」设置：关掉后 addDanmaku 直接提前返回，
    // 弹幕集合保持为空、ticker 近乎免费（Offstage 是停不了 Ticker 的）。
    showDanmakuState.value = AppSettingsController.instance.danmuEnable.value &&
        (!isSecondaryTile || AppSettingsController.instance.multiPlayTileDanmaku.value);
    followed.value = FollowService.instance.getFollowExist(historyId);
    // 解冻：更新 lastWatchTime 并从休眠列表移除
    FollowService.instance.resumeUser(historyId);
    loadData();

    scrollController.addListener(scrollListener);
    _initDanmakuMask();
    if (Get.isRegistered<AppSettingsController>()) {
      final settings = AppSettingsController.instance;
      _chatTranslateLangWorker = ever<String>(
        settings.chatTranslateTargetLang,
        (_) => chatTranslator.invalidateForConfigChange(),
      );
      _chatTranslateModelWorker = ever<String>(
        settings.chatTranslateModel,
        (_) => chatTranslator.invalidateForConfigChange(),
      );
    }
    _proxyChangedSub = EventBus.instance.listen(
      EventBus.kProxyChanged,
      (_) {
        if (_mediaReleased) return;
        final target =
            (currentLineIndex >= 0 && currentLineIndex < playerUrls.length) ? playerUrls[currentLineIndex] : null;
        final proxyUrl = target == null ? null : ProxyService.maybeInstance?.resolvePlayerProxyForUrl(target);
        unawaited(applyPlayerProxy(proxyUrl));
      },
    );
    DanmakuEmoticonRenderer.acquireCache();
    super.onInit();
    // 批量入口预载的其余几路。放在 super.onInit() 之后，避免建格跟主格自己的初始化
    // 抢顺序（此时播放器与弹幕 WS 都已就位）。
    if (together.isNotEmpty) {
      // 移动端以前在这里被静默丢掉（关注页那颗按钮没有平台门，选 5 个只开第 1 路、
      // 还不提示）。视频区的平台门拆掉之后，批量入口在手机上是真的了。
      multiPlay.addRooms(together);
    }
  }

  void _initDanmakuMask() {
    rustDanmakuMask = DanmakuMask(
      baseWindowMs: AppSettingsController.instance.danmuWindowMs.value * 1000,
      bucketCount: AppSettingsController.instance.danmuWindowMs.value,
      useNormalization: AppSettingsController.instance.danmuTextNormalization.value,
      useFrequencyControl: AppSettingsController.instance.danmuFrequencyControl.value,
      maxFrequency: AppSettingsController.instance.danmuMaxFrequency.value,
    );
    danmakuTimer = Timer.periodic(
      // 多开时按槽位错峰：每 500ms 每个房间各有一次同步 FFI 的 allowListBatch 与一次
      // messages 追加，四路同相位会把它们挤在同一帧上。
      Duration(milliseconds: 500 + tileSlot * 125),
      (timer) {
        _processDanmakuBuffer();
        // sc同步计时调用 先刷后删
        _count = (_count + 1) % 2;
        if (_count == 0) {
          superChats.refresh();
          removeSuperChats();
        }
      },
    );
  }

  // 缓存降低跨线程消息开销 估算弹幕延迟在800ms左右
  void _processDanmakuBuffer() async {
    if (_isProcessingBuffer) return;
    if (danmakuBuffer.isEmpty) return;

    _isProcessingBuffer = true;
    try {
      final batch = List<LiveMessage>.from(danmakuBuffer);
      danmakuBuffer.clear();

      final batchMessages = batch.map((e) => e.message).toList();
      final nowMs = DateTime.now().millisecondsSinceEpoch;

      // 合并模式：不丢弹幕，窗口内的重复聚成一条并显示计数（保留热闹氛围）。
      // 与屏蔽模式共用同一套窗口计数，按批二选一调用。
      if (AppSettingsController.instance.danmakuMergeEnable.value) {
        final groups = await rustDanmakuMask.mergeListBatch(
          texts: batchMessages,
          nowMs: BigInt.from(nowMs),
        );
        _applyDanmakuMerge(batch, groups);
        return;
      }

      final allowedResults = await rustDanmakuMask.allowListBatch(
        texts: batchMessages,
        nowMs: BigInt.from(nowMs),
      );

      final filteredBatch = <LiveMessage>[];
      for (int i = 0; i < batch.length; i++) {
        if (allowedResults[i] == 1) {
          filteredBatch.add(batch[i]);
        }
      }

      if (filteredBatch.isEmpty) return;

      messages.addAll(filteredBatch);
      if (messages.length > _kMaxChatMessageCount && !disableAutoScroll.value) {
        messages.removeRange(0, messages.length - _kMaxChatMessageCount);
      }
      chatTranslator.onNewMessages(filteredBatch);
      chatTranslator.prune(messages);

      WidgetsBinding.instance.addPostFrameCallback((_) => chatScrollToBottom());
      if (!liveStatus.value || isBackground) {
        return;
      }

      addDanmaku(
        filteredBatch
            .map(
              (msg) => buildDanmakuContentItem(
                msg,
                formatColor: AppSettingsController.instance.danmuFormatColorEnable.value,
              ),
            )
            .toList(),
      );
    } finally {
      _isProcessingBuffer = false;
    }
  }

  /// 合并模式落地：新组新建展示项（聊天区 + 飘屏一次），已有分组仅原地更新计数。
  ///
  /// 飘屏库（canvas_danmaku）不支持更新已发射项，因此同批重复在发射时汇总为最终计数，
  /// 后续批次只更新聊天区计数，不再重复发射飘屏。
  void _applyDanmakuMerge(
    List<LiveMessage> batch,
    List<DanmakuMergeGroup> groups,
  ) {
    _pruneMergeEntries();

    final actions = planDanmakuMerge(
      batch: batch,
      groups: groups,
      lookup: (key) => _mergeEntries[key]?.message,
    );

    final newItems = <LiveMessage>[];
    final flyItems = <DanmakuContentItem>[];
    var touched = false;

    for (final action in actions) {
      switch (action) {
        case DanmakuMergeCreate():
          action.message.repeatCount = action.count;
          _mergeEntries[action.key] = _DanmakuMergeEntry(action.message);
          newItems.add(action.message);
          flyItems.add(
            buildDanmakuContentItem(
              action.message,
              formatColor: AppSettingsController.instance.danmuFormatColorEnable.value,
              text: danmakuMergeText(action.message.message, action.count),
            ),
          );
          touched = true;
        case DanmakuMergeBump():
          final entry = _mergeEntries[action.key];
          if (entry == null) continue;
          entry.lastSeen = DateTime.now();
          entry.message.repeatCount = action.count;
          final index = messages.indexOf(entry.message);
          if (index < 0) continue;
          // 同一对象写回原位：RxList 通知重建，ValueKey 不变 ⇒ 这一行不会重放入场动画
          messages[index] = entry.message;
          touched = true;
        case DanmakuMergeSkip():
          break;
      }
    }

    if (!touched) return;

    if (newItems.isNotEmpty) {
      messages.addAll(newItems);
      if (messages.length > _kMaxChatMessageCount && !disableAutoScroll.value) {
        messages.removeRange(0, messages.length - _kMaxChatMessageCount);
      }
      chatTranslator.onNewMessages(newItems);
      chatTranslator.prune(messages);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => chatScrollToBottom());

    if (!liveStatus.value || isBackground) {
      return;
    }
    if (flyItems.isNotEmpty) {
      addDanmaku(flyItems);
    }
  }

  /// 清掉窗口外的展示项：Rust 侧计数已滑出窗口，不会再有 bump 命中它们。
  void _pruneMergeEntries() {
    final now = DateTime.now();
    final ttl = Duration(
      milliseconds: AppSettingsController.instance.danmuWindowMs.value * 1000 + 5000,
    );
    _mergeEntries.removeWhere(
      (_, entry) => now.difference(entry.lastSeen) > ttl,
    );
  }

  void scrollListener() {
    if (!scrollController.hasClients) {
      return;
    }
    final position = scrollController.position;
    _lastChatScrollOffset = position.pixels;
    final atBottom = position.extentAfter <= _kChatBottomTolerance;
    // 已经贴底时上滑不暂停跟随：`extentAfter` 只按剩余可滚距离判断，用户此时
    // 看到的仍是最新一条；这类「轻推一下就回弹」若切进暂停态，会出现按钮闪一下
    // 又被恢复计时器撤销的观感。
    if (position.userScrollDirection == ScrollDirection.forward && !atBottom) {
      disableAutoScroll.value = true;
    }
    if (disableAutoScroll.value) {
      _scheduleChatFollowResume(atBottom: atBottom);
    }
  }

  /// 上滑翻历史后，手动滑回底部并停手 [_kChatFollowResumeDelay] 就恢复跟随最新。
  ///
  /// 以前只有「最新」按钮能解除 [disableAutoScroll]，用户滑回底部后再来新消息
  /// 列表会停在原处。这里按「已到底 + 滚动静止」判定：每次滚动都重排倒计时，
  /// 因此计时从**最后一次**滚动开始算；期间到达的新消息不会取消它——人已经在
  /// 底部，意图就是继续跟最新。
  void _scheduleChatFollowResume({required bool atBottom}) {
    _cancelChatFollowResume();
    if (!atBottom) {
      return;
    }
    _startChatFollowResumeTimer();
  }

  void _startChatFollowResumeTimer() {
    _chatFollowResumeTimer = Timer(_kChatFollowResumeDelay, () {
      if (!disableAutoScroll.value || !scrollController.hasClients) {
        _chatFollowResumeTimer = null;
        return;
      }
      // 拖动或惯性还没停：再等一轮，别在用户手里抢滚动位置。按住不动时框架
      // 走 HoldScrollActivity（isScrolling 为 false），这里识别不到；那一瞬列表
      // 本就贴底，恢复也只会落回原位。
      if (scrollController.position.isScrollingNotifier.value) {
        _startChatFollowResumeTimer();
        return;
      }
      resumeChatFollow(animate: true);
    });
  }

  void _cancelChatFollowResume() {
    _chatFollowResumeTimer?.cancel();
    _chatFollowResumeTimer = null;
  }

  /// 立刻回到「跟随最新」：解除上滑暂停并落到底。
  ///
  /// 「最新」按钮与 [_startChatFollowResumeTimer] 共用这一条出口，避免两条
  /// 路径对「是否还排着恢复倒计时」各持一份判断。
  ///
  /// [animate] 默认 false（瞬移）：按钮可能要跨过上百条积压。自动恢复时用户
  /// 本就停在底部附近，交给平滑滚底更自然。
  void resumeChatFollow({bool animate = false}) {
    _cancelChatFollowResume();
    disableAutoScroll.value = false;
    chatScrollToBottom(animate: animate);
  }

  /// 聊天列表重新挂载（退出全屏、切换布局）时接回滚动位置。
  ///
  /// 全屏分支只保留视频区，聊天区整棵子树会被销毁；退出后新的 ScrollPosition
  /// 从 0 开始，若不补这一步就会停在最旧一条，直到下一条消息触发滚底。
  /// 仍处于「跟随最新」时直接落到底；上滑看历史时回到离开前的位置。
  void restoreChatScrollOnMount() {
    if (!scrollController.hasClients) {
      return;
    }
    if (!disableAutoScroll.value) {
      chatScrollToBottom(animate: false);
      return;
    }
    final offset = _lastChatScrollOffset;
    if (offset == null) {
      return;
    }
    scrollController.jumpTo(
      offset.clamp(0.0, scrollController.position.maxScrollExtent).toDouble(),
    );
  }

  /// 初始化自动关闭倒计时
  void initAutoExit() {
    if (AppSettingsController.instance.autoExitEnable.value) {
      autoExitEnable.value = true;
      autoExitMinutes.value = AppSettingsController.instance.autoExitDuration.value;
      setAutoExit();
    } else {
      autoExitMinutes.value = AppSettingsController.instance.roomAutoExitDuration.value;
    }
  }

  void takePageOwnership(LiveRoomController previous) {
    previous.isSecondaryTile = true;
    previous.autoExitTimer?.cancel();
    isSecondaryTile = false;
    inheritWindowState(previous);
    sidebarVisible.value = previous.sidebarVisible.value;
    chatTab.value = previous.chatTab.value;
    autoExitEnable.value = previous.autoExitEnable.value;
    autoExitMinutes.value = previous.autoExitMinutes.value;
    delayAutoExit.value = previous.delayAutoExit.value;
    if (autoExitEnable.value) {
      final safeRemaining = previous.countdown.value > 0 ? previous.countdown.value : autoExitMinutes.value * 60;
      setAutoExit(remaining: safeRemaining > 0 ? safeRemaining : 1);
    }
    initMediaControls();
    syncMediaControls();
  }

  void setAutoExit({int? remaining}) {
    // 定时关闭是**会话级**：倒计时归页面主格一份，退出时 exit(0) 收整个 app。
    // 副格碰它就是第二份倒计时 + 第二个 exit(0)，而且用户看到的「还剩几分钟」
    // 会和主格那份对不上。这道门与 [onInit] 里 `!isSecondaryTile` 那道同源，
    // 放在这里是因为 [showAutoExitSheet] 也可能被副格的入口触发。
    if (isSecondaryTile) {
      return;
    }
    if (!autoExitEnable.value) {
      autoExitTimer?.cancel();
      return;
    }
    autoExitTimer?.cancel();
    countdown.value = remaining ?? autoExitMinutes.value * 60;
    autoExitTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      countdown.value -= 1;
      if (countdown.value <= 0) {
        timer = Timer(const Duration(seconds: 10), () async {
          await _recordingService?.stopRecording(
            reason: RecordingStopReason.timerExit,
          );
          await ScreenAwakeService.instance.releaseAll();
          exit(0);
        });
        autoExitTimer?.cancel();
        // 多开时把「关的是几路」讲清楚：到点退的是整个 app，不只是当前这一格。
        final routes = multiPlay.isActive ? multiPlay.slots.length : 0;
        var delay = await Utils.showAlertDialog(
          routes > 1 ? "定时关闭已到时，将关闭全部 $routes 路播放，是否延迟关闭?" : "定时关闭已到时,是否延迟关闭?",
          title: "延迟关闭",
          confirm: "延迟",
          cancel: "关闭",
          selectable: true,
        );
        if (delay) {
          timer.cancel();
          delayAutoExit.value = true;
          showAutoExitSheet();
          setAutoExit();
        } else {
          delayAutoExit.value = false;
          // 到点直接退 app：先收尾录制再清理会话，避免截断录像或误录。
          await _recordingService?.stopRecording(
            reason: RecordingStopReason.timerExit,
          );
          multiPlay.dispose();
          await ScreenAwakeService.instance.releaseAll();
          exit(0);
        }
      }
    });
  }
  // 弹窗逻辑

  void refreshRoom() {
    //messages.clear();
    superChats.clear();
    liveDanmaku.stop();
    // 强制越过本地预取缓存，确保手动刷新重新拉取详情、清晰度与直链。
    if (_cacheRoomId.isNotEmpty) {
      LiveRoomPrefetch.invalidate(site.id, _cacheRoomId);
    }
    LiveRoomPrefetch.invalidate(site.id, roomId);

    loadData();
  }

  /// 聊天栏始终滚动到底部
  ///
  /// 用动画而不是 jumpTo：一次到一批消息时列表是滑上去的，已有内容不会
  /// 整块瞬移。刷屏时按 [_kChatScrollThrottle] 节流，窗口结束时若还有积压
  /// 再补滚一次，保证最后一批也落在视野里。
  ///
  /// [animate] 为 false 时直接跳到底，给「最新」按钮用：积压可能上百条，
  /// 500ms 划过整段历史只会看到一片模糊；新到消息仍走动画。
  void chatScrollToBottom({bool animate = true}) {
    if (!scrollController.hasClients || disableAutoScroll.value) {
      return;
    }
    if (!animate) {
      _chatScrollTimer?.cancel();
      _chatScrollTimer = null;
      _chatScrollPending = false;
      scrollController.jumpTo(scrollController.position.maxScrollExtent);
      return;
    }
    if (_chatScrollTimer != null) {
      _chatScrollPending = true;
      return;
    }
    _chatScrollTimer = Timer(_kChatScrollThrottle, () {
      _chatScrollTimer = null;
      if (!_chatScrollPending) {
        return;
      }
      _chatScrollPending = false;
      chatScrollToBottom();
    });
    unawaited(
      scrollController.animateTo(
        scrollController.position.maxScrollExtent,
        duration: _kChatScrollDuration,
        curve: Curves.linearToEaseOut,
      ),
    );
  }

  /// 消费一条消息的入场动画名额：第一次返回 true，之后同一条消息因列表项
  /// 回收/重建再次取用都返回 false。
  ///
  /// 上滑翻历史（[disableAutoScroll]）时不播动画，但照样记账，回看旧消息
  /// 不会一片闪动。
  bool claimChatMessageEntrance(LiveMessage message) {
    if (!_chatEntrancePlayed.add(message)) {
      return false;
    }
    if (_chatEntrancePlayed.length > _kMaxChatMessageCount * 2) {
      _chatEntrancePlayed.removeWhere((e) => !messages.contains(e));
    }
    return !disableAutoScroll.value;
  }

  /// 初始化弹幕接收事件
  void initDanmau() {
    liveDanmaku.onMessage = onWSMessage;
    liveDanmaku.onClose = onWSClose;
    liveDanmaku.onReady = onWSReady;
  }

  /// 接收到WebSocket信息
  void onWSMessage(LiveMessage msg) async {
    if (msg.type == LiveMessageType.chat) {
      if (!_passesDanmakuShield(msg.message, userName: msg.userName)) {
        return;
      }

      // 录制取样：位于屏蔽检查之后、去重/合并/屏幕渲染之前，保留每条重复普通弹幕。
      _recordingService?.onFilteredChatDanmaku(
        tileId: tileId,
        text: msg.message,
        colorRgb: ((msg.color.r & 0xFF) << 16) | ((msg.color.g & 0xFF) << 8) | (msg.color.b & 0xFF),
        mode: 1,
      );

      // 弹幕去重（Rust DanmakuMask，每 500ms 批量判定）：开启即全量生效。
      // 早期的"前 50 条跳过去重"热身门槛是 Dart 逐条同步实现防开屏卡 UI 的遗留，
      // Rust FFI 批量判定无此顾虑，且进房历史弹幕回放恰是最需要去重的场景。
      if (AppSettingsController.instance.danmakuMaskEnable.value) {
        danmakuBuffer.add(msg);
      } else {
        if (messages.length > _kMaxChatMessageCount && !disableAutoScroll.value) {
          messages.removeAt(0);
        }
        messages.add(msg);
        chatTranslator.onNewMessages([msg]);
        chatTranslator.prune(messages);
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => chatScrollToBottom(),
        );
        if (!liveStatus.value || isBackground) {
          return;
        }

        addDanmaku([
          buildDanmakuContentItem(
            msg,
            formatColor: AppSettingsController.instance.danmuFormatColorEnable.value,
          ),
        ]);
      }
    } else if (msg.type == LiveMessageType.online) {
      online.value = msg.data;
    } else if (msg.type == LiveMessageType.superChat) {
      // set newest sc at the top， limit 20 better I think
      // unique ensures from front
      // 没想到 huya-data居然会有时间戳不准的问题
      LiveSuperChatMessage scData = msg.data;
      bool contain = superChats.any(
        (s) => s.price == scData.price && s.userName == scData.userName && s.message == scData.message,
      );
      if (!contain) {
        superChats.insert(0, msg.data);
        if (superChats.length > 20) {
          superChats.removeRange(20, superChats.length);
        }
        // 仅收录进房历史回填完成后的实时醒目留言，且复用屏蔽规则。
        if (_superChatHistoryLoaded && _passesDanmakuShield(scData.message, userName: scData.userName)) {
          _recordingService?.onFilteredChatDanmaku(
            tileId: tileId,
            text: '[SC] ${scData.message}',
            colorRgb: 0xFFFFFF,
            mode: 5,
          );
        }
      }
    }
  }

  /// 添加当前房间屏蔽词
  void addCurBlockWord(String word) {
    // 为剥离getx做准备
    if (!followUserBlock.value!.blockWords.contains(word) && word != "") {
      followUserBlock.value!.blockWords.add(word);
      FollowBlockService.instance.addBlockWord(
        siteId: site.id,
        roomId: roomId,
        word: word,
      );
      followUserBlock.refresh();
    }
    AppOverlay.showToast("已屏蔽词:$word");
  }

  void delCurBlockWord(String word) {
    if (followUserBlock.value!.blockWords.contains(word)) {
      followUserBlock.value!.blockWords.remove(word);
      FollowBlockService.instance.removeBlockWord(
        siteId: site.id,
        roomId: roomId,
        word: word,
      );
      followUserBlock.refresh();
    }
  }

  /// 添加当前房间屏蔽用户
  void addCurBlockAccount(String accName) {
    bool exists = followUserBlock.value!.blockAccounts.any(
      (acc) => acc.name == accName,
    );
    if (!exists && accName != "") {
      //todo: temp use uid == 0
      var accInMessage = messages.firstWhereOrNull(
        (e) => e.userName == accName,
      );
      var accId = accInMessage?.userId ?? "0";
      var acc = FollowUserBlockAccount(uid: accId, name: accName);
      followUserBlock.value!.blockAccounts.add(acc);
      FollowBlockService.instance.addBlockAccount(
        siteId: site.id,
        roomId: roomId,
        account: acc,
      );
      followUserBlock.refresh();
    }
    AppOverlay.showToast("已屏蔽用户:$accName");
  }

  void delCurBlockAccount(String accName) {
    bool exists = followUserBlock.value!.blockAccounts.any(
      (acc) => acc.name == accName,
    );
    if (exists) {
      followUserBlock.value!.blockAccounts.removeWhere(
        (e) => e.name == accName,
      );
      FollowBlockService.instance.removeBlockAccount(
        siteId: site.id,
        roomId: roomId,
        name: accName,
      );
      followUserBlock.refresh();
    }
  }

  /// 添加一条系统消息
  void addSysMsg(String msg) {
    messages.add(
      LiveMessage(
        type: LiveMessageType.chat,
        userName: "LiveSysMessage",
        message: msg,
        color: LiveMessageColor.white,
      ),
    );
  }

  /// 接收到WebSocket关闭信息
  void onWSClose(String msg) {
    addSysMsg(msg);
    _recordingService?.onDanmakuDisconnected(tileId);
  }

  /// WebSocket准备就绪
  void onWSReady() {
    addSysMsg("弹幕服务器连接正常");
    _recordingService?.onDanmakuReconnected(tileId);
  }

  /// 加载直播间信息
  ///
  /// 加载态由播放器区自己表达（`buildMediaPlayer`：详情为空 → 转圈），不再用
  /// 整窗 `SmartDialog`：它等的只是房间详情，却会把刷新时仍在播放的画面压暗、
  /// 并锁住窗口级动作。多开各格同理，见 `multi_play_tile.dart` 的 `_buildStates`。
  void loadData() async {
    timeShift.reset();
    final generation = ++_playbackSelectionGeneration;
    try {
      loadError.value = false;
      error = null;
      errorStackTrace = null;
      addSysMsg("正在读取直播间信息");
      // 本次加载针对哪一路；换台时上一次的请求可能更晚落地
      final target = roomId;
      // 缓存键统一用**进入时的**房间号：抖音在下面会把 roomId 重写成 19 位真实房间号，
      // 若三个缓存点各用各的 id，预取写入的 key 永远命中不了（还会留两份重复条目）。
      _cacheRoomId = target;
      final cachedDetail = LiveRoomPrefetch.takeDetail(site.id, target);
      final loaded = cachedDetail ?? await site.liveSite.getRoomDetail(roomId: target);
      // 世代守卫：换台后旧请求晚到会把上一路的标题/封面/在线数盖到新房间上。
      // 只认最后一次发起的那个（注意要放在下面抖音改写 roomId 之前判断，
      // 否则会被那个改写误伤）。
      if (_mediaReleased || generation != _playbackSelectionGeneration || roomId != target) return;
      if (cachedDetail == null) LiveRoomPrefetch.putDetail(site.id, target, loaded);
      detail.value = loaded;

      if (site.id == Constant.kDouyin) {
        // 1.6.0之前收藏的WebRid
        // 1.6.0收藏的RoomID
        // 1.6.0之后改回WebRid
        if (detail.value!.roomId != roomId) {
          var oldId = roomId;
          rxRoomId.value = detail.value!.roomId;
          if (followed.value) {
            // 更新关注列表
            DBService.instance.deleteFollow("${site.id}_$oldId");
            DBService.instance.addFollow(
              FollowUser(
                id: "${site.id}_$roomId",
                roomId: roomId,
                siteId: site.id,
                userName: detail.value!.userName,
                face: detail.value!.userAvatar,
                addTime: DateTime.now(),
              ),
            );
          } else {
            followed.value = DBService.instance.getFollowExist(
              "${site.id}_$roomId",
            );
          }
        }
      }

      addHistory();
      // 确认房间关注状态
      followed.value = FollowService.instance.getFollowExist(
        "${site.id}_$roomId",
      );
      online.value = detail.value!.online;
      liveStatus.value = detail.value!.status || detail.value!.isRecord;
      followUserBlock.value = FollowBlockService.instance.getBlock(
        siteId: site.id,
        roomId: roomId,
      );
      _recordingService?.updateResolvedRoomIdentity(
        tileId: tileId,
        siteId: site.id,
        roomId: roomId,
        roomTitle: detail.value!.title,
        anchorName: detail.value!.userName,
        qualityLabel: currentQualityInfo.value,
        streamKind: _currentStreamKind,
      );
      // 标题/封面/主播名刚就位，马上刷一次通知：直播流稳定时 playing/buffering
      // 可以很久不跳，等事件的话用户看到的会一直是上一路的元数据。
      syncMediaControls();
      if (liveStatus.value) {
        getSuperChatMessage();
        getPlayQualities();
        addSysMsg("开始连接弹幕服务器");
        initDanmau();
        liveDanmaku.start(detail.value?.danmakuData);
      }
      if (detail.value!.isRecord) {
        addSysMsg("当前主播未开播，正在轮播录像");
      }
    } catch (e, st) {
      if (_mediaReleased || generation != _playbackSelectionGeneration) return;
      error = e;
      errorStackTrace = st;
      Log.e(errorMessage ?? e.toString(), st);
      //AppOverlay.showToast(e.toString());
      loadError.value = true;
    }
  }

  /// 聊天区当前页码（0 聊天 / 1 SC / 2 关注 / 3 设置）。
  ///
  /// 挂在**页面主格**而不是聚焦格上：`_ChatTabs` 是页面级 UI，快捷键也认这个对象，
  /// 两边共用一份才不会各读各的。放在这里而不是页面 state 里，是因为直播间页的
  /// 聊天区会被多开的悬浮抽屉重建，重建时要能从这儿接回上次停在哪个 Tab。
  final chatTab = 0.obs;

  /// [chatTab] 里「关注」那一页的下标。快捷键 G 与 `_ChatTabs` 都引用它，
  /// 免得两处各自数 Tab 顺序。
  static const int kChatTabFollow = 2;

  /// 初始化播放器
  void getPlayQualities() async {
    currentQuality = -1;
    final generation = _playbackSelectionGeneration;

    final int qualityLevel;
    final String target;
    final List<LivePlayQuality> playQualities;
    try {
      // 连接类型判定是平台调用，串在取清晰度中间纯属白等，先发出去再等它。
      final qualityLevelFuture = getQualityLevel();
      target = roomId;
      final cachedQualities = LiveRoomPrefetch.takeQualities(
        site.id,
        _cacheRoomId,
      );
      if (cachedQualities != null) {
        playQualities = cachedQualities;
      } else {
        playQualities = await site.liveSite.getPlayQualities(
          detail: detail.value!,
        );
        if (_mediaReleased || generation != _playbackSelectionGeneration) return;
        // 空结果不缓存：这次抖动是瞬时的，缓存住会让重试在 90 秒内一直走空。
        if (playQualities.isNotEmpty) {
          LiveRoomPrefetch.putQualities(site.id, _cacheRoomId, playQualities);
        }
      }

      if (playQualities.isEmpty) {
        AppOverlay.showToast("无法读取播放清晰度");
        return;
      }
      qualities.assignAll(playQualities);
      qualityLevel = await qualityLevelFuture;
      if (_mediaReleased || generation != _playbackSelectionGeneration) return;
      if (qualityLevel == 2) {
        //最高
        currentQuality = 0;
      } else if (qualityLevel == 0) {
        //最低
        currentQuality = playQualities.length - 1;
      } else {
        //中间值
        int middle = (playQualities.length / 2).floor();
        currentQuality = middle;
      }
    } catch (e) {
      Log.logPrint(e);
      AppOverlay.showToast("无法读取播放清晰度");
      return;
    }

    try {
      await getPlayUrl();
    } catch (e) {
      Log.logPrint(e);
      AppOverlay.showToast("无法读取播放地址");
      return;
    }
    if (site.id == Constant.kDouyin &&
        !playQualities.any((item) => item.quality == "原画") &&
        _originRecoveryStartedFor != target) {
      _originRecoveryStartedFor = target;
      unawaited(
        _recoverMissingOrigin(target, qualityLevel, currentQualityInfo.value),
      );
    }
  }

  /// 抖音的画质列表会偶发降级；首帧先按现有档位播，后台重新取一次详情，
  /// 补回“原画”后再无感切换。正常列表已含原画时不会发这次请求。
  Future<void> _recoverMissingOrigin(
    String target,
    int qualityLevel,
    String expectedQuality,
  ) async {
    final generation = _playbackSelectionGeneration;
    try {
      // 等起播稳定后再重取，避免和首个视频连接抢带宽。
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (roomId != target || _mediaReleased || generation != _playbackSelectionGeneration) {
        return;
      }
      final freshDetail = await site.liveSite.getRoomDetail(roomId: target);
      if (_mediaReleased || generation != _playbackSelectionGeneration || roomId != target || !freshDetail.status) {
        return;
      }
      final fresh = await site.liveSite.getPlayQualities(detail: freshDetail);
      if (_mediaReleased ||
          generation != _playbackSelectionGeneration ||
          fresh.isEmpty ||
          !fresh.any((item) => item.quality == "原画") ||
          currentQualityInfo.value != expectedQuality ||
          _cdnFailoverInProgress ||
          _qualityNames(fresh) == _qualityNames(qualities)) {
        return;
      }
      final previousCount = qualities.length;
      final index = LiveRoomPrefetch.indexForLevel(qualityLevel, fresh.length);
      detail.value = freshDetail;
      LiveRoomPrefetch.putQualities(site.id, _cacheRoomId, fresh);
      qualities.assignAll(fresh);
      currentQuality = index;
      await getPlayUrl();
      Log.i(
        '[quality] 后台刷新补回清晰度：'
        '$previousCount -> ${fresh.length} 档，当前 ${fresh[index].quality}',
      );
    } catch (e) {
      // 后台刷新失败不打扰用户，现有缓存与当前播放继续可用。
      Log.d('[quality] 后台刷新清晰度失败: $e');
    }
  }

  static String _qualityNames(Iterable<LivePlayQuality> list) => list.map((item) => item.quality).join('|');

  Future<int> getQualityLevel() async {
    var qualityLevel = AppSettingsController.instance.qualityLevel.value;
    try {
      var connectivityResult = await (Connectivity().checkConnectivity());
      if (connectivityResult.first == ConnectivityResult.mobile) {
        qualityLevel = AppSettingsController.instance.qualityLevelCellular.value;
      }
    } catch (e) {
      Log.logPrint(e);
    }
    return qualityLevel;
  }

  Future<void> getPlayUrl() async {
    timeShift.reset();
    _cancelActiveCdnFailover(CdnAutoSwitchOutcome.cancelledByUser);
    final generation = ++_playbackSelectionGeneration;
    // 手动换房/换清晰度是用户主动行为：立即解除恢复抑制与终态标记。
    _recoveryGate.reset();
    _playbackFailureFinalized = false;
    _stopPlaybackHealthMonitor();
    currentQualityInfo.value = qualities[currentQuality].quality;
    currentLineInfo.value = "";
    currentLineIndex = -1;
    final quality = qualities[currentQuality];
    final cachedPlay = LiveRoomPrefetch.takePlayUrl(
      site.id,
      _cacheRoomId,
      quality.quality,
    );
    final LivePlayUrl playUrl;
    if (cachedPlay != null) {
      playUrl = cachedPlay;
    } else {
      playUrl = await site.liveSite.getPlayUrls(
        detail: detail.value!,
        quality: quality,
      );
      if (_mediaReleased || generation != _playbackSelectionGeneration) return;
      if (playUrl.urls.isEmpty) {
        AppOverlay.showToast("无法读取播放地址");
        return;
      }
      LiveRoomPrefetch.putPlayUrl(
        site.id,
        _cacheRoomId,
        quality.quality,
        playUrl,
      );
    }
    // 被动学习：即使两项优选开关均关闭，也仅从已有取流结果中本地去重记录新主机。
    CdnPoolService.instance.observe(site.id, playUrl.urls);
    // 起播优选关闭时严格保留平台默认顺序，只解析元数据供展示与手动选线使用。
    final lines =
        _cdnFlags.shouldRankOnStartup ? _rankPlayLinesSync(playUrl.urls) : parsePlayLinesPreserveOrder(playUrl.urls);
    final resolvedLines = lines.isNotEmpty ? lines : parsePlayLinesPreserveOrder(playUrl.urls);
    if (resolvedLines.isEmpty) {
      playLines = const [];
      _lineHostOrder = const [];
      playUrls.assignAll(playUrl.urls);
    } else {
      playLines = resolvedLines;
      _lineHostOrder = PlayLineRanker.hostOrderOf(resolvedLines);
      playUrls.assignAll(resolvedLines.map((e) => e.url)); // 深拷贝
    }
    playHeaders = playUrl.headers;
    _playUrlRenewContexts = _buildRenewContexts();
    currentLineIndex = 0;
    currentLineInfo.value = "线路${currentLineIndex + 1}";
    //重置错误次数
    mediaErrorRetryCount = 0;
    _pendingWarmupUrls = playUrl.urls;
    _pendingWarmupHeaders = playUrl.headers;
    await initPlaylist();
    if (_mediaReleased || generation != _playbackSelectionGeneration) return;
    _armWarmupsAfterFirstFrame();
  }

  /// 首帧稳定后预取关注列表里的相邻房间，供上下键换台直接命中缓存。
  ///
  /// 只预取「同一个平台」的相邻项：跨平台换台本来就是另一套请求链路，
  /// 预取也救不了，还会白占带宽。
  void _scheduleNeighborPrefetch() {
    _prefetchTimer?.cancel();
    _prefetchTimer = Timer(kPrefetchDelay, () async {
      try {
        // 预取必须用**和播放同一个档位口径**：否则用户设的是「中/低」画质时，
        // 预取回来的是最高档直链，命中不了还白花带宽。
        final level = await getQualityLevel();
        final follows =
            FollowService.instance.liveList.where((follow) => follow.siteId == site.id).toList(growable: false);
        if (follows.length < 2) {
          return;
        }
        final index = follows.indexWhere((follow) => follow.roomId == roomId);
        if (index < 0) {
          return;
        }
        for (var offset = 1; offset <= LiveRoomPrefetch.prefetchRadius; offset++) {
          for (final delta in [offset, -offset]) {
            final next = (index + delta) % follows.length;
            final target = follows[next];
            if (target.roomId == roomId) {
              continue;
            }
            // 串行 await：服务里按平台做了互斥，并发调用会被直接拒掉
            // （表现为「只预取了下一个邻居，上一个永远不预取」）。
            await LiveRoomPrefetch.warmUp(
              site,
              target.roomId,
              qualityLevel: level,
            );
          }
        }
      } catch (e) {
        Log.logPrint(e);
      }
    });
  }

  /// 同步优选：静态序 + 缓存里的 CDN 顺序（顺序决策全在 core，这里只做映射）。
  List<LivePlayLine> _rankPlayLinesSync(List<String> urls) {
    final List<LivePlayLine> ranked;
    try {
      ranked = PlayLineRanker.rank(
        platformId: site.id,
        urls: urls,
        preferHls: _preferHlsForRank,
      );
    } catch (e) {
      // FFI 层故障（RustLib 未初始化等）也要退回原序：优选绝不能挡住起播。
      Log.logPrint(e);
      return const [];
    }
    final cached = CdnOrderCache.get(site.id);
    if (cached.isEmpty || ranked.length < 2) {
      return _preferHealthyCdnLines(_sortByCdnScore(ranked));
    }
    final byUrl = <String, LivePlayLine>{
      for (final line in ranked) line.url: line,
    };
    final ordered = PlayLineRanker.reorder(
      urls: ranked.map((e) => e.url).toList(growable: false),
      hostOrder: cached,
    );
    final reordered = ordered.map((url) => byUrl[url]).whereType<LivePlayLine>().toList(growable: false);
    return _preferHealthyCdnLines(_sortByCdnScore(reordered));
  }

  /// 按播放中实测评分重排；同分保持原序，续流的 host 下标契约不变。
  List<LivePlayLine> _sortByCdnScore(List<LivePlayLine> lines) {
    final sorted = CdnScoreCache.sortByScore(
      site.id,
      lines,
      (line) => line.host,
    );
    for (var i = 0; i < sorted.length; i++) {
      if (sorted[i].host != lines[i].host) {
        Log.d(
          '[cdn-score] ${sorted.map((e) => '${e.host}:${CdnScoreCache.rankScoreOf(site.id, e.host).toStringAsFixed(2)}').join(', ')}',
        );
        break;
      }
    }
    return sorted;
  }

  /// 已确认饥饿的 CDN 家族排到后面，但**不丢弃**：全部节点都被拉黑时仍能起播，
  /// 黑名单只改变尝试顺序，不能让直播间直接无流可放。
  List<LivePlayLine> _preferHealthyCdnLines(List<LivePlayLine> lines) {
    if (lines.length < 2) {
      return lines;
    }
    final healthy = <LivePlayLine>[];
    final blocked = <LivePlayLine>[];
    for (final line in lines) {
      if (CdnHealthCache.isBlocked(site.id, line.host)) {
        blocked.add(line);
      } else {
        healthy.add(line);
      }
    }
    return <LivePlayLine>[...healthy, ...blocked];
  }

  Timer? _cdnWarmTimer;
  Timer? _cdnSupplementTimer;
  Timer? _prefetchTimer;
  String? _originRecoveryStartedFor;

  /// 抖音播放健康监控：首帧稳定后按秒读取 mpv 状态。
  /// - 编码兼容兜底（无视频轨）始终保持生效；
  /// - 卡顿自动优选仅在开关开启且实际连续缓冲满 10 秒时触发。
  static const Duration _kPlaybackHealthStartupDelay = Duration(seconds: 5);
  static const Duration _kCdnHealthLogInterval = Duration(seconds: 5);
  static const int _kFreshPlaybackFetchAttempts = 3;

  Timer? _playbackHealthTimer;
  final CdnStallTracker _stallTracker = CdnStallTracker();
  bool _playbackHealthSampleInFlight = false;
  bool _cdnFailoverInProgress = false;
  int _failoverRoundId = 0;
  CdnAutoSwitchOutcome? _activeFailoverCancelOutcome;
  DateTime? _playbackHealthStartedAt;
  DateTime? _lastCdnHealthLogAt;
  int _playbackSelectionGeneration = 0;

  /// 等首帧的播放事件订阅 + 兜底定时器（复用播放器时 playing 是边沿事件，
  /// 可能不再触发，所以必须有兜底）。
  StreamSubscription<bool>? _firstPlaySub;
  Timer? _firstPlayFallback;
  bool _warmupsStarted = false;
  List<String> _pendingWarmupUrls = const [];
  Map<String, String>? _pendingWarmupHeaders;

  /// 首帧之后才启动预热/预取：起播瞬间它们会和播放器抢带宽，反而拖慢首帧。
  void _armWarmupsAfterFirstFrame() {
    _warmupsStarted = false;
    _firstPlaySub?.cancel();
    _firstPlayFallback?.cancel();
    _firstPlaySub = player.stream.playing.listen((playing) {
      if (playing) {
        _startWarmups();
      }
    });
    // 兜底：playing 已是 true（复用播放器）时事件不会再发，用定时器收口。
    _firstPlayFallback = Timer(
      kPrefetchDelay + const Duration(seconds: 2),
      _startWarmups,
    );
  }

  void _startWarmups() {
    if (_warmupsStarted) {
      return;
    }
    _warmupsStarted = true;
    _firstPlaySub?.cancel();
    _firstPlaySub = null;
    _firstPlayFallback?.cancel();
    _firstPlayFallback = null;
    final flags = _cdnFlags;
    if (flags.shouldProbeAfterFirstFrame) {
      _scheduleCdnWarmup(_pendingWarmupUrls, _pendingWarmupHeaders);
    } else {
      _cdnWarmTimer?.cancel();
    }
    if (flags.shouldSupplementAfterFirstFrame && site.id == Constant.kDouyin) {
      _scheduleDouyinCandidateSupplement();
    } else {
      _cdnSupplementTimer?.cancel();
    }
    _scheduleNeighborPrefetch();
    _startPlaybackHealthMonitor();
  }

  void _startPlaybackHealthMonitor() {
    _playbackHealthTimer?.cancel();
    _stallTracker.reset();
    _playbackHealthStartedAt = DateTime.now();
    _lastCdnHealthLogAt = null;
    if (site.id != Constant.kDouyin) {
      return;
    }
    _playbackHealthTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(_samplePlaybackHealth()),
    );
  }

  /// 手动切清晰度/线路后重新给监控足够的稳定窗口，避免把起播抖动算成卡顿。
  void _restartPlaybackHealthWindow() {
    _stallTracker.reset();
    _playbackHealthStartedAt = DateTime.now();
  }

  void _cancelActiveCdnFailover(CdnAutoSwitchOutcome reason) {
    if (!_cdnFailoverInProgress) {
      return;
    }
    _activeFailoverCancelOutcome ??= reason;
    _failoverRoundId++;
    _cdnFailoverInProgress = false;
  }

  void _stopPlaybackHealthMonitor() {
    if (_cdnFlags.shouldRecordScores) {
      CdnScoreCache.flush();
    }
    _cdnWarmTimer?.cancel();
    _cdnSupplementTimer?.cancel();
    _playbackHealthTimer?.cancel();
    _playbackHealthTimer = null;
    _playbackHealthSampleInFlight = false;
    _stallTracker.reset();
    _playbackHealthStartedAt = null;
  }

  Future<void> _samplePlaybackHealth() async {
    if (_mediaReleased ||
        _playbackHealthSampleInFlight ||
        !liveStatus.value ||
        detail.value == null ||
        detail.value!.isRecord ||
        player.state.completed ||
        site.id != Constant.kDouyin) {
      return;
    }
    final startedAt = _playbackHealthStartedAt;
    if (startedAt == null || DateTime.now().difference(startedAt) < _kPlaybackHealthStartupDelay) {
      return;
    }

    final generation = _playbackSelectionGeneration;
    _playbackHealthSampleInFlight = true;
    try {
      final sample = await readPlaybackHealth();
      if (sample == null || generation != _playbackSelectionGeneration || _playbackHealthStartedAt == null) {
        return;
      }
      if (sample.paused || timeShift.interacting) {
        _stallTracker.reset();
        return;
      }

      // 播放已恢复：立即取消进行中的自动优选，晚到的候选不再切线，也不计入限频。
      if (_cdnFailoverInProgress) {
        if (!sample.pausedForCache) {
          _cancelActiveCdnFailover(CdnAutoSwitchOutcome.cancelledByRecovery);
        }
        return;
      }

      final flags = _cdnFlags;
      if (flags.shouldRecordScores) {
        CdnScoreCache.record(site.id, lineHost(currentLineIndex), sample);
      }

      final now = DateTime.now();
      if (sample.pausedForCache &&
          (_lastCdnHealthLogAt == null || now.difference(_lastCdnHealthLogAt!) >= _kCdnHealthLogInterval)) {
        _lastCdnHealthLogAt = now;
        Log.w(
          '[cdn-health] host=${lineHost(currentLineIndex)} '
          'cache=${sample.cacheSeconds.toStringAsFixed(2)}s '
          'buffering=${sample.cacheBufferingState.toStringAsFixed(0)}% '
          'pausedForCache=${sample.pausedForCache} '
          'stall=${_stallTracker.currentStallDuration(now).inSeconds}s',
        );
      }

      // 「有音频但无视频轨」是编码不受支持的典型表现（mpv 丢掉视频轨后继续播
      // 音频，不再报错），换 CDN 没用，必须换到 H.264 / HLS 兜底线路。
      final missingVideo = await hasNoVideoTrack();
      if (_mediaReleased || generation != _playbackSelectionGeneration || timeShift.interacting) return;
      if (missingVideo) {
        if (_handleNoVideoTrack()) {
          return;
        }
      }

      if (!flags.shouldAutoSwitchOnStall) {
        _stallTracker.reset();
        return;
      }
      final stalled = _stallTracker.add(
        sample,
        interacting: timeShift.interacting,
        now: now,
      );
      if (stalled) {
        _stallTracker.reset();
        await _handlePlaybackStarvation();
      }
    } catch (e, st) {
      // 监控本身不能影响播放；属性不可读或平台实现异常时只记录一次本轮异常。
      Log.e('[cdn-health] 读取播放健康度失败: $e', st);
    } finally {
      _playbackHealthSampleInFlight = false;
    }
  }

  /// 处理「有音频但无视频轨」：换到下一条线路。
  ///
  /// 返回 true 表示已接手（换线或已到终态），本轮监控不必再走饥饿判定。
  ///
  /// 这是 [mediaError] 识别出编码不支持后的**兜底**：mpv 报完一次错误就丢掉
  /// 视频轨继续播音频，之后不再产生错误事件，光靠错误计数驱动换线永远走不到。
  bool _handleNoVideoTrack() {
    if (_cdnFailoverInProgress || _mediaReleased) {
      return false;
    }
    final nextIndex = currentLineIndex + 1;
    if (nextIndex >= playUrls.length) {
      // 已是最后一条线路：没有可换的了，明确提示而不是留一块黑屏。
      _stopPlaybackHealthMonitor();
      _playbackFailureFinalized = true;
      timeShift.reset();
      errorMsg.value = "当前直播间编码不受支持";
      ScreenAwakeService.instance.release(this);
      AppOverlay.showToast("当前直播间使用的视频编码不受支持，无法播放");
      Log.w('[no-video] 所有线路均无视频轨（编码不支持），停止重试');
      return true;
    }
    Log.w(
      '[no-video] 线路${currentLineIndex + 1} 无视频轨（编码不支持），'
      '换到线路${nextIndex + 1}',
    );
    AppOverlay.showToast('当前线路编码不受支持，已切换线路');
    // 换线会重置 mediaErrorRetryCount；这里同样清零，避免上一条线路的
    // 失败次数让新线路一上来就少掉重试机会。
    changePlayLine(nextIndex);
    return true;
  }

  Future<bool> _handlePlaybackStarvation({bool fromFailure = false}) async {
    if (_cdnFailoverInProgress || _mediaReleased || site.id != Constant.kDouyin || !_cdnFlags.shouldAutoSwitchOnStall) {
      return false;
    }
    if (!CdnAutoAttemptLimiter.shared.canAttempt()) {
      Log.w('[cdn-health] 自动优选仍在冷却期或已达 10 分钟上限，静默跳过');
      return false;
    }

    final oldHost = lineHost(currentLineIndex);
    if (oldHost.isEmpty) {
      Log.w('[cdn-health] 无法识别当前 CDN 主机，跳过自动优选');
      return false;
    }

    final roundId = ++_failoverRoundId;
    final generation = _playbackSelectionGeneration;
    final qualityName = currentQualityInfo.value;
    _cdnFailoverInProgress = true;
    _activeFailoverCancelOutcome = null;
    _stallTracker.reset();
    final blockedFamily = CdnHealthCache.markSlow(site.id, oldHost);
    if (_cdnFlags.shouldRecordScores) {
      CdnScoreCache.penalize(site.id, oldHost);
    }
    Log.w(
      '[cdn-health] 触发自动优选 (${fromFailure ? 'playback_failure' : 'continuous_stall'})，'
      '避开 $blockedFamily，准备重新取流',
    );

    var outcome = CdnAutoSwitchOutcome.requestFailed;
    try {
      final fresh = await _fetchFreshDouyinPlayback(
        blockedFamily: blockedFamily,
        preferredQuality: qualityName,
        roundId: roundId,
        generation: generation,
      );
      if (roundId != _failoverRoundId ||
          _activeFailoverCancelOutcome != null ||
          generation != _playbackSelectionGeneration ||
          _mediaReleased ||
          site.id != Constant.kDouyin ||
          !_cdnFlags.shouldAutoSwitchOnStall) {
        outcome = _activeFailoverCancelOutcome ??
            (_mediaReleased ? CdnAutoSwitchOutcome.cancelledByExit : CdnAutoSwitchOutcome.cancelledByUser);
        Log.d('[cdn-health] 自动优选已取消 (${outcome.name})，不切线不计次');
        return false;
      }
      if (fresh == null) {
        outcome = CdnAutoSwitchOutcome.noCandidate;
        Log.w('[cdn-health] 未找到可替换的健康 CDN，静默保持原线路');
        return false;
      }

      _playbackSelectionGeneration++;
      await _applyFreshPlayback(fresh);
      outcome = CdnAutoSwitchOutcome.switched;
      final newHost = lineHost(currentLineIndex);
      Log.i('[cdn-health] 自动换线成功: $blockedFamily -> $newHost');
      if (outcome.shouldShowToast && !_mediaReleased) {
        AppOverlay.showToast(kCdnAutoSwitchSuccessToast);
      }
      return true;
    } catch (e, st) {
      if (_activeFailoverCancelOutcome != null) {
        outcome = _activeFailoverCancelOutcome!;
      } else if (_mediaReleased) {
        outcome = CdnAutoSwitchOutcome.cancelledByExit;
      } else if (roundId != _failoverRoundId || generation != _playbackSelectionGeneration) {
        outcome = CdnAutoSwitchOutcome.cancelledByUser;
      } else {
        outcome = CdnAutoSwitchOutcome.requestFailed;
        Log.e('[cdn-health] 自动优选请求失败（静默）: $e', st);
      }
      return false;
    } finally {
      if (roundId == _failoverRoundId) {
        _cdnFailoverInProgress = false;
        _activeFailoverCancelOutcome = null;
        _restartPlaybackHealthWindow();
      }
      // 冷却从本轮结束时开始计时；被取消的轮次不计入。
      CdnAutoAttemptLimiter.shared.recordFinished(outcome);
    }
  }

  Future<_FreshDouyinPlayback?> _fetchFreshDouyinPlayback({
    required String blockedFamily,
    required String preferredQuality,
    required int roundId,
    required int generation,
  }) async {
    final targetRoomId = _cacheRoomId.isNotEmpty ? _cacheRoomId : roomId;
    final poolFamilies = CdnPoolService.instance.poolFor(site.id)?.families ?? const <String>{};
    for (var attempt = 0; attempt < _kFreshPlaybackFetchAttempts; attempt++) {
      if (roundId != _failoverRoundId ||
          generation != _playbackSelectionGeneration ||
          _mediaReleased ||
          !_cdnFlags.shouldAutoSwitchOnStall) {
        return null;
      }
      try {
        final freshDetail = await site.liveSite.getRoomDetail(roomId: targetRoomId).timeout(const Duration(seconds: 8));
        if (roundId != _failoverRoundId || generation != _playbackSelectionGeneration || _mediaReleased) {
          return null;
        }
        if (!freshDetail.status && !freshDetail.isRecord) {
          return null;
        }
        final freshQualities = await site.liveSite.getPlayQualities(
          detail: freshDetail,
        );
        if (roundId != _failoverRoundId || generation != _playbackSelectionGeneration || _mediaReleased) {
          return null;
        }
        if (freshQualities.isEmpty) {
          continue;
        }
        var qualityIndex = freshQualities.indexWhere(
          (q) => q.quality == preferredQuality,
        );
        if (qualityIndex < 0) {
          qualityIndex = currentQuality.clamp(0, freshQualities.length - 1).toInt();
        }
        final freshQuality = freshQualities[qualityIndex];
        final play = await site.liveSite.getPlayUrls(
          detail: freshDetail,
          quality: freshQuality,
        );
        if (roundId != _failoverRoundId || generation != _playbackSelectionGeneration || _mediaReleased) {
          return null;
        }
        CdnPoolService.instance.observe(site.id, play.urls);
        // 故障切换候选比较与起播排序完全分开，不读取/写入起播缓存序。
        final lines = parsePlayLinesPreserveOrder(play.urls);
        if (lines.isEmpty) {
          continue;
        }

        final candidateIndex = selectStallFallbackCandidate(
          hosts: lines.map((line) => line.host).toList(growable: false),
          blockedFamily: blockedFamily,
          familyOf: CdnHealthCache.cdnFamilyOf,
          isBlocked: (host) => CdnHealthCache.isBlocked(site.id, host),
          poolFamilies: poolFamilies,
        );
        if (candidateIndex < 0) {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          continue;
        }

        LiveRoomPrefetch.putDetail(site.id, targetRoomId, freshDetail);
        LiveRoomPrefetch.putQualities(site.id, targetRoomId, freshQualities);
        LiveRoomPrefetch.putPlayUrl(
          site.id,
          targetRoomId,
          freshQuality.quality,
          play,
        );
        return _FreshDouyinPlayback(
          detail: freshDetail,
          qualities: freshQualities,
          qualityIndex: qualityIndex,
          play: play,
          lines: lines,
          lineIndex: candidateIndex,
        );
      } catch (e) {
        Log.d('[cdn-health] 第 ${attempt + 1} 次重新取流失败: $e');
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }
    return null;
  }

  Future<void> _applyFreshPlayback(_FreshDouyinPlayback fresh) async {
    final generation = _playbackSelectionGeneration;
    detail.value = fresh.detail;
    online.value = fresh.detail.online;
    qualities.assignAll(fresh.qualities);
    currentQuality = fresh.qualityIndex;
    currentQualityInfo.value = fresh.qualities[fresh.qualityIndex].quality;

    playLines = fresh.lines;
    _lineHostOrder = PlayLineRanker.hostOrderOf(fresh.lines);
    playUrls.assignAll(fresh.lines.map((line) => line.url));
    playHeaders = fresh.play.headers;
    _playUrlRenewContexts = _buildRenewContexts();
    currentLineIndex = fresh.lineIndex;
    currentLineInfo.value = '线路${currentLineIndex + 1}';
    mediaErrorRetryCount = 0;

    _pendingWarmupUrls = fresh.play.urls;
    _pendingWarmupHeaders = fresh.play.headers;
    await initPlaylist();
    if (_mediaReleased || generation != _playbackSelectionGeneration) return;
    _armWarmupsAfterFirstFrame();
  }

  /// 首帧之后在后台测一轮 CDN 时延，把结果沉淀给**下次**切台用。
  ///
  /// 仅在「起播 CDN 优选」开启时运行；延迟启动避免与首帧抢带宽。
  void _scheduleCdnWarmup(List<String> urls, Map<String, String>? headers) {
    _cdnWarmTimer?.cancel();
    if (!_cdnFlags.shouldProbeAfterFirstFrame || urls.length < 2) {
      return;
    }
    final generation = _playbackSelectionGeneration;
    _cdnWarmTimer = Timer(kCdnWarmupDelay, () async {
      if (_mediaReleased || generation != _playbackSelectionGeneration || !_cdnFlags.shouldProbeAfterFirstFrame) {
        return;
      }
      try {
        final lines = await PlayLineRanker.probe(
          platformId: site.id,
          urls: urls,
          headers: headers,
          budgetMs: kCdnWarmupBudgetMs,
          preferHls: _preferHlsForRank,
        );
        if (_mediaReleased || generation != _playbackSelectionGeneration || !_cdnFlags.shouldProbeAfterFirstFrame) {
          return;
        }
        final healthy = _preferHealthyCdnLines(lines);
        if (healthy.length > 1) {
          CdnOrderCache.put(site.id, PlayLineRanker.hostOrderOf(healthy));
        }
      } catch (e) {
        Log.logPrint(e);
      }
    });
  }

  /// 首帧之后异步尝试为当前单 CDN 的抖音画质补充候选（不切换、不重启、不提示）。
  void _scheduleDouyinCandidateSupplement() {
    _cdnSupplementTimer?.cancel();
    if (site.id != Constant.kDouyin || !_cdnFlags.shouldSupplementAfterFirstFrame) {
      return;
    }
    if (CdnPoolService.instance.familiesOfUrls(site.id, playUrls).length > 1) {
      return;
    }
    final generation = _playbackSelectionGeneration;
    final targetRoomId = _cacheRoomId.isNotEmpty ? _cacheRoomId : roomId;
    final expectedQuality = currentQualityInfo.value;
    _cdnSupplementTimer = Timer(kCdnWarmupDelay, () async {
      if (_mediaReleased ||
          generation != _playbackSelectionGeneration ||
          roomId != targetRoomId && _cacheRoomId != targetRoomId ||
          currentQualityInfo.value != expectedQuality ||
          _cdnFailoverInProgress ||
          !_cdnFlags.shouldSupplementAfterFirstFrame) {
        return;
      }
      try {
        final freshDetail = await site.liveSite.getRoomDetail(roomId: targetRoomId).timeout(const Duration(seconds: 8));
        if (_mediaReleased ||
            generation != _playbackSelectionGeneration ||
            currentQualityInfo.value != expectedQuality ||
            !freshDetail.status ||
            !_cdnFlags.shouldSupplementAfterFirstFrame) {
          return;
        }
        final freshQualities = await site.liveSite.getPlayQualities(
          detail: freshDetail,
        );
        if (_mediaReleased ||
            generation != _playbackSelectionGeneration ||
            currentQualityInfo.value != expectedQuality ||
            !_cdnFlags.shouldSupplementAfterFirstFrame) {
          return;
        }
        final matchIndex = freshQualities.indexWhere(
          (q) => q.quality == expectedQuality,
        );
        if (matchIndex < 0) {
          return;
        }
        final play = await site.liveSite.getPlayUrls(
          detail: freshDetail,
          quality: freshQualities[matchIndex],
        );
        if (_mediaReleased ||
            generation != _playbackSelectionGeneration ||
            currentQualityInfo.value != expectedQuality ||
            !_cdnFlags.shouldSupplementAfterFirstFrame) {
          return;
        }
        CdnPoolService.instance.observe(site.id, play.urls);
      } catch (e) {
        Log.d('[cdn-supplement] 首帧后补充候选失败（静默）: $e');
      }
    });
  }

  /// 斗鱼直链 300 秒后会被 CDN 主动断开，为每条线路登记续流上下文，
  /// 交给中转在到期前自行重取；其余平台不经过中转。
  List<StreamRenewContext>? _buildRenewContexts() {
    if (site.id != Constant.kDouyu) {
      return null;
    }
    final roomDetail = detail.value!;
    final quality = qualities[currentQuality];
    // 捕获快照：闭包读字段会在切换清晰度后拿到**新**主机序，把旧清晰度的直链
    // 按新顺序重排 —— 下标就错位了。
    final hostOrder = _lineHostOrder;
    return List.generate(playUrls.length, (line) {
      return StreamRenewContext(
        roomId: roomDetail.roomId,
        quality: quality.quality,
        line: line,
        fetchUrls: () async {
          final fresh = await site.liveSite.getPlayUrls(
            detail: roomDetail,
            quality: quality,
          );
          // 直链刷新后字符串全变、主机稳定：按起播时确定的主机序重排，
          // 保证 `line` 下标仍指向同一条 CDN（否则续流会悄悄换线路）。
          return PlayLineRanker.reorder(urls: fresh.urls, hostOrder: hostOrder);
        },
      );
    });
  }

  void changePlayLine(int index) {
    _cancelActiveCdnFailover(CdnAutoSwitchOutcome.cancelledByUser);
    _playbackSelectionGeneration++;
    currentLineIndex = index;
    //重置错误次数
    mediaErrorRetryCount = 0;
    _playbackFailureFinalized = false;
    _restartPlaybackHealthWindow();
    setPlayer();
  }

  bool get useAndroidBilibiliPlayer => Platform.isAndroid && site.id == Constant.kBiliBili;

  Media _mediaForUrl(String url) {
    // 中转地址是本地 http，不改写协议，防盗链头由中转服务补在上游连接上。
    if (StreamRelayService.instance.isRelayUrl(url)) return Media(url);
    if (url.startsWith('http://') && AppSettingsController.instance.playerForceHttps.value) {
      url = url.replaceFirst('http://', 'https://');
    }
    final headers = buildPlaybackHttpHeaders(
      siteId: site.id,
      baseHeaders: playHeaders,
    );
    return Media(url, httpHeaders: headers);
  }

  Future<void> initPlaylist() async {
    timeShift.reset();
    final generation = _playbackSelectionGeneration;
    currentLineInfo.value = "线路${currentLineIndex + 1}";
    errorMsg.value = "";

    // 媒体真正替换前先封存旧分段并清空内核录制目标。
    await _recordingService?.onBeforeMediaReplace(tileId, willResume: true);
    if (_mediaReleased || generation != _playbackSelectionGeneration) return;

    // 斗鱼等平台的直链带硬性寿命（300 秒后 CDN 主动断开），先包一层本地
    // 续流中转，把「每 5 分钟断一次」变成一条对播放器不中断的流。
    await buildPlayerUrls();
    if (_mediaReleased || generation != _playbackSelectionGeneration) return;

    // 初始化播放器并设置 ao 参数
    await initializePlayer(androidBilibili: useAndroidBilibiliPlayer);
    if (_mediaReleased || generation != _playbackSelectionGeneration) return;
    if (useAndroidBilibiliPlayer) {
      // 每次只交给 mpv 一条直链，避免内核自动推进播放列表与应用换线同时发生。
      await setPlayer();
    } else {
      final firstTarget = (currentLineIndex >= 0 && currentLineIndex < playerUrls.length)
          ? playerUrls[currentLineIndex]
          : (playerUrls.isNotEmpty ? playerUrls.first : null);
      await applyPlayerProxy(
        firstTarget == null ? null : ProxyService.maybeInstance?.resolvePlayerProxyForUrl(firstTarget),
      );
      if (_mediaReleased || generation != _playbackSelectionGeneration) return;
      await player.open(Playlist(playerUrls.map(_mediaForUrl).toList()));
      _startTimeShift(generation);
      _scheduleRecordingResumeAfterSwitch(generation);
    }
    if (_mediaReleased || generation != _playbackSelectionGeneration) return;
    // 换台抑制位在这里解开（流的起点 = 新房间元数据的起点），并把通知重新挂上。
    // 此刻 playing 还是 false，所以只会发布元数据，不会去拉前台服务。
    _mediaSuppressed = false;
    syncMediaControls();
  }

  /// 刷新 [playerUrls]：可续流的线路替换为本地中转地址，其余保持直链。
  ///
  /// 中转起不来的单条线路直接退回直链——最坏结果只是断流问题照旧，
  /// 不影响这次播放。
  Future<void> buildPlayerUrls() async {
    final generation = ++_relayGeneration;
    _releaseRelaySessions();

    final urls = List<String>.from(playUrls);
    playerUrls = urls;

    final renewContexts = _playUrlRenewContexts;
    if (renewContexts == null) {
      return;
    }

    final relay = StreamRelayService.instance;
    final forceHttps = AppSettingsController.instance.playerForceHttps.value;
    final registered = <String>[];
    for (var i = 0; i < urls.length && i < renewContexts.length; i++) {
      final renew = renewContexts[i];
      try {
        final upstreamUrl = forceHttps ? urls[i].replaceAll("http://", "https://") : urls[i];
        final localUrl = await relay.register(
          url: upstreamUrl,
          renew: renew,
          headers: playHeaders,
        );
        urls[i] = localUrl;
        registered.add(localUrl);
      } catch (e) {
        Log.logPrint(e);
      }
    }

    if (generation != _relayGeneration) {
      // 期间又刷新过一轮：这批会话已作废，立即回收避免泄漏。
      for (final url in registered) {
        relay.release(url);
      }
      return;
    }
    _relaySessions.addAll(registered);
  }

  /// 回收本控制器登记的续流会话（断开上游连接，释放端口资源）。
  ///
  /// 释放后播放器若还持着旧中转地址，请求会拿到 404，等同一次流结束，
  /// 走 [mediaEnd] 的正常重试路径。
  void _releaseRelaySessions() {
    for (final url in _relaySessions) {
      StreamRelayService.instance.release(url);
    }
    _relaySessions.clear();
  }

  String? _activeBilibiliUrl;
  int? _activeBilibiliGeneration;

  static bool _matchesOpenFailureUrl(String error, String targetUrl) {
    const prefix = 'Failed to open ';
    if (!error.startsWith(prefix)) return false;
    var failedTarget = error.substring(prefix.length).trim();
    if (failedTarget.endsWith('.')) {
      failedTarget = failedTarget.substring(0, failedTarget.length - 1).trim();
    }
    if (failedTarget.length >= 2 &&
        ((failedTarget.startsWith("'") && failedTarget.endsWith("'")) ||
            (failedTarget.startsWith('"') && failedTarget.endsWith('"')))) {
      failedTarget = failedTarget.substring(1, failedTarget.length - 1).trim();
    }
    return failedTarget == targetUrl || failedTarget.contains(targetUrl);
  }

  Future<void> setPlayer({bool reopen = false}) async {
    if (_mediaReleased || currentLineIndex < 0 || currentLineIndex >= playerUrls.length) return;
    timeShift.reset();
    final generation = _playbackSelectionGeneration;
    await _recordingService?.onBeforeMediaReplace(tileId, willResume: true);
    if (_mediaReleased || generation != _playbackSelectionGeneration) return;
    if (appliedTimeShift != timeShiftOptions) {
      await applyLiveCache();
      if (_mediaReleased || generation != _playbackSelectionGeneration) return;
    }
    currentLineInfo.value = "线路${currentLineIndex + 1}";
    errorMsg.value = "";

    await applyPlayerProxy(
      ProxyService.maybeInstance?.resolvePlayerProxyForUrl(playerUrls[currentLineIndex]),
    );
    if (_mediaReleased || generation != _playbackSelectionGeneration) return;

    if (useAndroidBilibiliPlayer) {
      final media = _mediaForUrl(playerUrls[currentLineIndex]);
      _activeBilibiliUrl = media.uri;
      _activeBilibiliGeneration = _playbackSelectionGeneration;
      await player.open(media);
    } else {
      _activeBilibiliUrl = null;
      _activeBilibiliGeneration = null;
      if (reopen) {
        // mpv 对已经选中的 playlist-pos 可能不做任何处理。缓存停滞时必须重新开流。
        await player.open(
          Playlist(
            playerUrls.map(_mediaForUrl).toList(),
            index: currentLineIndex,
          ),
        );
      } else {
        await player.jump(currentLineIndex);
      }
    }
    _startTimeShift(generation);
    _scheduleRecordingResumeAfterSwitch(generation);
  }

  /// 换线/切清晰度/重开流时 `playing` 状态可能保持 `true` 而不触发边沿事件，
  /// 这里主动在短暂稳定后通知录制服务开启新分段（仅在仍希望录制且同房间时生效）。
  void _scheduleRecordingResumeAfterSwitch(int generation) {
    final service = _recordingService;
    if (service == null || !service.isRecordingTile(tileId)) return;
    Future<void>.delayed(const Duration(milliseconds: 400), () {
      if (_mediaReleased || generation != _playbackSelectionGeneration) return;
      if (playbackPlaying && !player.state.completed) {
        _handleRecordingPlayingChanged(true);
      }
    });
  }

  /// 恢复（重拉/换线）合并闸门：一次坏分片会同时产生解码噪音、tcp 错误与 EOS，
  /// 不合并就会在几秒内反复重拉、反复清空直播缓冲（表现为永远在缓冲）。
  final RecoveryCoalescer _recoveryGate = RecoveryCoalescer();

  /// 重试次数：0=尚未重拉过，1=重拉过一次，2=同线重拉已用尽（该换线了）。
  int mediaErrorRetryCount = 0;

  /// 末线终态只处理一次：同一故障的后续事件不再重复弹窗/重复改写 UI。
  bool _playbackFailureFinalized = false;

  @override
  void mediaEnd() {
    super.mediaEnd();
    if (_mediaReleased || _playbackFailureFinalized) return;
    if (!_recoveryGate.tryAcquire()) {
      Log.d("播放结束事件在恢复抑制期内，忽略");
      return;
    }
    unawaited(
      _recoverPlayback(
        "播放结束",
        playbackEnded: true,
      ).whenComplete(_recoveryGate.release),
    );
  }

  /// 统一的重试/换线推进：同线重拉两次 → 换下一条线路 → 末线终态。
  ///
  /// [playbackEnded] 区分正常 EOS 与错误路径：末线 EOS 置 [liveStatus]=false
  /// （直播确实结束），末线错误展示「播放失败」。调用方须已持有 [_recoveryGate]。
  Future<void> _recoverPlayback(
    String reason, {
    required bool playbackEnded,
  }) async {
    if (_playbackFailureFinalized) {
      return;
    }
    if (mediaErrorRetryCount < 2) {
      Log.d("$reason，尝试第${mediaErrorRetryCount + 1}次刷新");
      final generation = _playbackSelectionGeneration;
      if (mediaErrorRetryCount == 1) {
        //延迟一秒再刷新
        await Future.delayed(const Duration(seconds: 1));
        // 延迟期间用户切了线路/清晰度或已被释放：放弃本次恢复，
        // 否则会在新会话上叠一次多余的重拉。
        if (generation != _playbackSelectionGeneration || _mediaReleased) {
          return;
        }
      }
      mediaErrorRetryCount += 1;
      //刷新一次
      await setPlayer();
      return;
    }

    // 同线重拉已用尽：换下一条线路；已是末线则是真的播不下去了。
    if (playUrls.length - 1 == currentLineIndex) {
      if (!playbackEnded &&
          site.id == Constant.kDouyin &&
          _cdnFlags.shouldAutoSwitchOnStall &&
          !_cdnFailoverInProgress) {
        final switched = await _handlePlaybackStarvation(fromFailure: true);
        if (switched) {
          return;
        }
      }
      _playbackFailureFinalized = true;
      timeShift.reset();
      if (playbackEnded) {
        // 遍历线路，如果全部链接都断开就是直播结束了。
        liveStatus.value = false;
        unawaited(
          _recordingService?.onStreamInterrupted(
            tileId: tileId,
            confirmedOffline: true,
          ),
        );
      } else {
        errorMsg.value = "播放失败";
        AppOverlay.showToast(reason);
        unawaited(
          _recordingService?.onStreamInterrupted(
            tileId: tileId,
            confirmedOffline: false,
            terminalReason: RecordingStopReason.streamEnded,
          ),
        );
      }
      Log.d("播放失败（所有线路均已尝试）");
      // 重试与换线都穷尽：这一路不会再有声画，释放常亮。
      ScreenAwakeService.instance.release(this);
      return;
    }
    // 还有下一条线路：换线重连期间**不**释放常亮（见 ScreenAwakeService）。
    Log.d("$reason，换到下一条线路（线路${currentLineIndex + 2}）");
    changePlayLine(currentLineIndex + 1);
  }

  /// 这次错误是否属于「换 CDN 解决不了」的一类。
  ///
  /// 解码器初始化失败、FLV 里出现内核不认识的 CodecID 等错误，重拉同一条线路
  /// 只会拿到同一份流再失败一次；而 mpv 报完这一次之后会**丢掉视频轨、继续播
  /// 音频**（`playing` 仍为 true，不再产生错误事件），所以靠
  /// [mediaErrorRetryCount] 累计到换线阈值永远走不到。
  ///
  /// 这类错误必须立刻 [changePlayLine]，让 HLS / H.264 兜底线路有机会接手。
  static bool _isUnrecoverableMediaError(String error) {
    const markers = <String>[
      // mpv：Codec list 里没有可用解码器
      'Failed to initialize a decoder',
      // libavformat：FLV 的 CodecID 不在规范内（如抖音私有的 12 = HEVC）
      'is not implemented',
      'unknown codec',
      'Could not find codec parameters',
    ];
    return markers.any(error.contains);
  }

  @override
  void mediaError(String error) {
    super.mediaError(error);
    if (timeShift.nativeSeeking) return;
    if (_mediaReleased || _playbackFailureFinalized || currentLineIndex < 0) return;
    // 一条新直链可能在上次恢复的 1.5s 冷却期内立即失败。这是独立的打开失败，
    // 不能当作同一坏分片的解码噪音丢掉。迟到的旧线路或旧房间错误也不能推进当前线路。
    final trimmedError = error.trim();
    if (useAndroidBilibiliPlayer && trimmedError.startsWith('Failed to open ')) {
      final activeUrl = _activeBilibiliUrl;
      if (activeUrl == null ||
          _activeBilibiliGeneration != _playbackSelectionGeneration ||
          currentLineIndex >= playerUrls.length) {
        return;
      }
      if (!_matchesOpenFailureUrl(trimmedError, activeUrl)) return;
      final next = currentLineIndex + 1;
      if (next < playerUrls.length) {
        Log.w('B 站直播流打开失败，切换至线路${next + 1}');
        changePlayLine(next);
      } else {
        _playbackFailureFinalized = true;
        timeShift.reset();
        errorMsg.value = '播放失败，请刷新重试';
        ScreenAwakeService.instance.release(this);
      }
      return;
    }
    // 编码不支持类错误：原地重试必然无效，直接换线。
    // 若已是最后一条线路则无路可换，落到下面按「播放失败」收尾。
    if (_isUnrecoverableMediaError(error) && playUrls.length - 1 > currentLineIndex) {
      Log.d("播放失败（换 CDN 无效）：$error，直接换线");
      AppOverlay.showToast("当前线路编码不受支持，已切换线路");
      changePlayLine(currentLineIndex + 1);
      return;
    }
    if (!_recoveryGate.tryAcquire()) {
      Log.d("播放错误在恢复抑制期内，忽略：$error");
      return;
    }
    unawaited(
      _recoverPlayback(
        "播放失败：$error",
        playbackEnded: false,
      ).whenComplete(_recoveryGate.release),
    );
  }

  /// 音量均衡滤波链不可用（播放内核未编译音频滤镜）时被回调。
  ///
  /// af 链失败后音频轨道已被 mpv 判死，播放器层清掉 `af` 不会自动恢复出声，
  /// 这里重连当前线路重新拉流。
  @override
  void onVolumeNormalizeUnavailable() {
    setPlayer();
  }

  /// 读取SC
  void getSuperChatMessage() async {
    _superChatHistoryLoaded = false;
    try {
      var sc = await site.liveSite.getSuperChatMessage(
        roomId: detail.value!.roomId,
      );
      superChats.addAll(sc);
    } catch (e) {
      Log.logPrint(e);
      addSysMsg("SC读取失败");
    } finally {
      _superChatHistoryLoaded = true;
    }
  }

  /// 移除掉已到期的SC
  void removeSuperChats() async {
    var now = DateTime.now().millisecondsSinceEpoch;
    superChats.removeWhere((x) => x.endTime.millisecondsSinceEpoch <= now);
  }

  /// 添加历史记录
  void addHistory() {
    if (detail.value == null) {
      return;
    }
    var id = "${site.id}_$roomId";
    History history = History(
      id: id,
      roomId: roomId,
      siteId: site.id,
      userName: detail.value?.userName ?? "",
      face: detail.value?.userAvatar ?? "",
      updateTime: DateTime.now(),
    );
    HistoryService.instance.start(history);
  }

  /// 关注用户
  Future<void> followUser() async {
    if (detail.value == null) {
      return;
    }
    var id = "${site.id}_$roomId";
    var historyDurationSec = HistoryService.instance.getHistoryDurationSec(
      followUserId: id,
    );
    await FollowService.instance.addFollow(
      FollowUser(
        id: id,
        roomId: roomId,
        siteId: site.id,
        userName: detail.value?.userName ?? "",
        face: detail.value?.userAvatar ?? "",
        addTime: DateTime.now(),
        lastWatchTime: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        watchDurationSec: historyDurationSec,
      )
        ..liveStatus.value = liveStatus.value ? 2 : 1
        ..cover.value = detail.value?.cover ?? "",
    );
    followed.value = true;
    addHistory();
    EventBus.instance.emit(Constant.kUpdateFollow, id);
  }

  /// 打开当前主播详情页。
  ///
  /// 已关注时直接复用列表里的关注对象；未关注时用当前房间详情临时构造一份，
  /// 详情页会据 [FollowService.getFollowExist] 隐藏分组/备注/迁移等关注专属操作。
  void showAnchorDetail() {
    final info = detail.value;
    if (info == null) return;
    final id = "${site.id}_$roomId";
    final follow = DBService.instance.getFollow(id) ??
        FollowUser(
          id: id,
          roomId: roomId,
          siteId: site.id,
          userName: info.userName,
          face: info.userAvatar,
          addTime: DateTime.now(),
          watchDurationSec: HistoryService.instance.getHistoryDurationSec(
            followUserId: id,
          ),
          lastWatchTime: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        );
    follow
      ..userName = info.userName
      ..face = info.userAvatar
      ..liveStatus.value = liveStatus.value ? 2 : 1
      ..cover.value = info.cover
      ..title.value = info.title
      ..online.value = info.online;
    AppNavigator.toFollowInfo(follow);
  }

  /// 取消关注用户
  void removeFollowUser() async {
    if (detail.value == null) {
      return;
    }
    if (!await Utils.showAlertDialog("确定要取消关注该用户吗？", title: "取消关注")) {
      return;
    }

    var id = "${site.id}_$roomId";
    HistoryService.instance.stop(roomId: id);
    await FollowService.instance.removeFollowUser(id);
    followed.value = false;
    EventBus.instance.emit(Constant.kUpdateFollow, id);
  }

  void share() {
    if (detail.value == null) {
      return;
    }
    SharePlus.instance.share(ShareParams(text: detail.value!.url));
  }

  void copyUrl() {
    if (detail.value == null) {
      return;
    }
    Utils.copyToClipboard(detail.value!.url);
    AppOverlay.showToast("已复制直播间链接");
  }

  Future<void> visitWebLive() async {
    Uri uri = Uri.parse(detail.value!.url);
    if (await canLaunchUrl(uri) || runningInSandbox()) {
      await launchUrl(uri);
    } else {
      throw '无法打开网页 $uri';
    }
  }

  /// 「弹幕设置」本体：底部抽屉与右侧抽屉两个容器共用这一份。容器按 surface 选、
  /// 不按平台选——桌面条带／⋮ 与移动横屏全屏开的都是右侧抽屉。
  ///
  /// WHY 共用而不是两处各写一份：和 `buildScaleModeRadioList` 同一个理由——两个
  /// 容器之间该只有容器之差，可「关键词屏蔽」这条入口原先只长在底部抽屉那一份里，
  /// 桌面改成右侧抽屉后等于把这条入口弄丢了（条带／⋮ 进弹幕设置就再也进不去屏蔽）。
  /// 清单收在一处，这类分叉才写不出来。
  ///
  /// [onDismiss] 由容器各自给：关掉底部抽屉是 `Get.back`，关掉右侧抽屉是
  /// `Utils.hideRightDialog`，本体只管「先收起当前这层，再开这一路的屏蔽面板」。
  /// 屏蔽面板跟着 `this` 走，也就是打开这条 surface 的那一路（`target`），不是页面
  /// 主格——多开里副格设置的是副格自己的主播屏蔽词。
  ///
  /// [perStreamerShield] 控制「关键词屏蔽」是否进入按主播的屏蔽面板（默认关闭，回退至全局屏蔽设置页）。
  Widget buildDanmuSettingsBody({
    required VoidCallback onDismiss,
    bool perStreamerShield = false,
  }) {
    return DanmuSettingsView(
      danmakuController: danmakuController,
      liveDanmuEnabled: showDanmakuState,
      onLiveDanmuChanged: (enabled) {
        if (showDanmakuState.value != enabled) {
          toggleDanmaku();
        }
      },
      onTapDanmuShield: perStreamerShield
          ? () {
              onDismiss();
              showFollowBlockShield();
            }
          : null,
    );
  }

  /// 底部打开弹幕设置；[perStreamerShield] 为 true 时进入按主播的屏蔽面板，否则跳转全局屏蔽设置页。
  void showDanmuSettingsSheet({
    bool perStreamerShield = true,
    double? maxHeight,
  }) {
    Utils.showBottomSheet(
      title: "弹幕设置",
      maxHeight: maxHeight,
      child: ListView(
        padding: AppStyle.edgeInsetsA12,
        children: [
          buildDanmuSettingsBody(
            onDismiss: () => AppRouter.pop(),
            perStreamerShield: perStreamerShield,
          ),
        ],
      ),
    );
  }

  void showQualitySheet() => showQualityLineSheet();

  void showPlayUrlsSheet() => showQualityLineSheet();

  void showQualityLineSheet({double? maxHeight}) {
    Utils.showBottomSheet(
      title: "清晰度与线路",
      maxHeight: maxHeight,
      // 抽屉会接管键盘焦点：Q 的收起循环要在抽屉内部自己认（见 dismissOnShortcut）。
      child: dismissOnShortcut(
        PlayerShortcut.quality,
        buildQualityLineList(onDismiss: AppRouter.pop),
      ),
    );
  }

  /// 清晰度与线路共用一份可选列表：每个选项仍然只改变自己的维度。
  Widget buildQualityLineList({required VoidCallback onDismiss}) {
    Future<void> selectQuality(int index) async {
      onDismiss();
      currentQuality = index;
      await getPlayUrl();
    }

    Future<void> copyQualityUrl(int index) async {
      try {
        final playUrl = await site.liveSite.getPlayUrls(
          detail: detail.value!,
          quality: qualities[index],
        );
        if (playUrl.urls.isNotEmpty) {
          Utils.copyToClipboard(playUrl.urls.first);
          AppHaptics.success();
          AppOverlay.showToast("已复制直链");
        } else {
          AppHaptics.warning();
          AppOverlay.showToast("无法获取播放链接");
        }
      } catch (e) {
        AppHaptics.error();
        AppOverlay.showToast("获取直链失败: $e");
      }
    }

    return PlayerQualityLineView(
      qualities: qualities,
      currentQuality: currentQuality,
      onQualitySelected: selectQuality,
      onCopyQualityUrl: copyQualityUrl,
      playUrls: playUrls,
      lineKindLabels: [
        for (var i = 0; i < playUrls.length; i++) lineKindLabel(i),
      ],
      currentLineIndex: currentLineIndex,
      onLineSelected: (value) {
        onDismiss();
        changePlayLine(value);
      },
    );
  }

  /// 「画面尺寸」弹层标题：多开模式下按 `multiPlay.isActive` 标明仅作用于当前格。
  String get scaleModeSheetTitle => multiPlay.isActive ? "画面尺寸 · 第${tileSlot + 1}路（仅这一格）" : "画面尺寸";

  /// 「画面尺寸」单选列表本体，供底部抽屉（移动）与右侧抽屉（桌面）复用。
  Widget buildScaleModeRadioList() {
    return Obx(() {
      final selected = effectiveScaleMode;
      final options = <(int, String)>[
        (0, "适应"),
        (1, "拉伸"),
        (2, "铺满"),
        (3, "16:9"),
        (4, "4:3"),
        (
          5,
          "自定义（${AppSettingsController.instance.aspectWidth.value}:${AppSettingsController.instance.aspectHeight.value}）",
        ),
      ];
      return Column(
        children: [
          for (final (value, label) in options)
            PressSurface(
              fill: AppPalette.transparent,
              shape: AppShape.none,
              onPressed: () {
                AppHaptics.selection();
                setScaleModeValue(value);
              },
              child: ListRow(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                leading: Checkbox(value: selected == value, onChanged: null, isCircle: true),
                title: Text(label),
              ),
            ),
        ],
      );
    });
  }

  void showPlayerSettingsSheet({double? maxHeight}) {
    Utils.showBottomSheet(
      title: scaleModeSheetTitle,
      maxHeight: maxHeight,
      child: ListView(
        padding: AppStyle.edgeInsetsV12,
        children: [buildScaleModeRadioList()],
      ),
    );
  }

  void showAspectRatioSheet() => showAspectRatioPanel(this);

  /// 「自定义缩放比例」表单本体；[onDismiss] 由容器给（底部抽屉 `Get.back`、右侧面板 `hideRightDialog`）。
  Widget buildAspectRatioBody({required VoidCallback onDismiss}) {
    return _AspectRatioFormBody(room: this, onDismiss: onDismiss);
  }

  void showFollowBlockShield({bool blockWords = true}) => showFollowBlockShieldPanel(this, blockWords: blockWords);

  /// 当前主播弹幕／用户屏蔽面板本体。
  Widget buildFollowBlockShieldBody({required bool blockWords}) {
    return _FollowBlockShieldBody(room: this, blockWords: blockWords);
  }

  void showFollowUserSheet({double? maxHeight}) {
    Utils.showBottomSheet(
      title: "关注列表",
      maxHeight: maxHeight,
      // 竖屏/进入抽屉的换台也走 G 的循环：抽屉内部自己认 G。
      child: dismissOnShortcut(
        PlayerShortcut.pick,
        Obx(
          () => Stack(
            children: [
              PrismRefreshView(
                onRefresh: FollowService.instance.refresh,
                child: ListView.builder(
                  itemCount: FollowService.instance.liveList.length,
                  itemBuilder: (_, i) {
                    var item = FollowService.instance.liveList[i];
                    return Obx(
                      () => FollowUserItem(
                        item: item,
                        playing: rxSite.value.id == item.siteId && rxRoomId.value == item.roomId,
                        onTap: () {
                          AppRouter.pop();
                          // 多画面模式下挑选的是「加入哪一格」，单画面模式仍是切换当前房间
                          multiPlay.onFollowItemTap(
                            Sites.allSites[item.siteId]!,
                            item.roomId,
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
              // 开播状态还没到（冷启动直接进直播间时 onInit 触发的那一轮）：
              // 空列表不等于「没人播」，先给加载反馈，别让人以为关注丢了。
              if (FollowService.instance.updating.value && FollowService.instance.liveList.isEmpty)
                const Positioned.fill(
                  child: IgnorePointer(
                    child: Center(child: ActivityIndicator(size: 28)),
                  ),
                ),
              if (Platform.isLinux || Platform.isWindows || Platform.isMacOS)
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: Obx(
                    () => DesktopRefreshButton(
                      refreshing: FollowService.instance.updating.value,
                      onPressed: FollowService.instance.refresh,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void showAutoExitSheet() => showAutoExitPanel(this);

  /// 「定时关闭」面板本体。
  Widget buildAutoExitBody() {
    return ListView(
      children: [
        Obx(
          () => SettingsSwitch(
            title: "启用定时关闭",
            value: autoExitEnable.value,
            onChanged: (e) {
              autoExitEnable.value = e;

              setAutoExit();
            },
          ),
        ),
        Obx(
          () => PressSurface(
            fill: AppPalette.transparent,
            shape: AppShape.none,
            onPressed: autoExitEnable.value
                ? () async {
                    final ctx = AppRouter.maybeContext;
                    if (ctx == null) return;
                    final hourCtrl = TextEditingController(
                      text: (autoExitMinutes.value ~/ 60).toString(),
                    );
                    final minCtrl = TextEditingController(
                      text: (autoExitMinutes.value % 60).toString(),
                    );
                    final value = await showFloatingDialog<Duration>(
                      context: ctx,
                      child: Builder(
                        builder: (dialogContext) => AlertDialog(
                          title: "自动关闭时间",
                          hasFields: true,
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(dialogContext).pop(),
                              child: const Text("取消"),
                            ),
                            TextButton(
                              onPressed: () {
                                final h = int.tryParse(hourCtrl.text.trim()) ?? 0;
                                final m = int.tryParse(minCtrl.text.trim()) ?? 0;
                                if (h < 0 || m < 0 || m > 59 || (h == 0 && m == 0)) {
                                  AppOverlay.showToast("请输入有效的小时和分钟（分钟 0–59）");
                                  return;
                                }
                                Navigator.of(dialogContext).pop(
                                  Duration(hours: h, minutes: m),
                                );
                              },
                              child: const Text("确定"),
                            ),
                          ],
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: hourCtrl,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                  ],
                                  decoration: const InputDecoration(hintText: "小时"),
                                ),
                              ),
                              AppStyle.hGap8,
                              const Text("小时"),
                              AppStyle.hGap12,
                              Expanded(
                                child: TextField(
                                  controller: minCtrl,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                  ],
                                  decoration: const InputDecoration(hintText: "分钟"),
                                ),
                              ),
                              AppStyle.hGap8,
                              const Text("分钟"),
                            ],
                          ),
                        ),
                      ),
                    );
                    hourCtrl.dispose();
                    minCtrl.dispose();
                    if (value == null || value.inMinutes <= 0) {
                      return;
                    }
                    autoExitMinutes.value = value.inMinutes;
                    AppSettingsController.instance.setRoomAutoExitDuration(
                      autoExitMinutes.value,
                    );
                    setAutoExit();
                  }
                : null,
            child: Opacity(
              opacity: autoExitEnable.value ? 1.0 : 0.45,
              child: ListRow(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                title: Text(
                  "自动关闭时间：${autoExitMinutes.value ~/ 60}小时${autoExitMinutes.value % 60}分钟",
                ),
                trailing: const Icon(AppIcons.chevronRight, size: 18),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 解析 `danmakuData`（Rust 契约 JSON 串，键为 snake_case）。
  ///
  /// Dart 侧的 `DouyinDanmakuArgs` / `HuyaDanmakuArgs` 已随 Rust 化重构删除，
  /// 这里直接读 JSON；缺字段时返回空 Map，让深链退化为浏览器打开。
  Map<String, dynamic> _danmakuArgsMap() {
    final raw = detail.value?.danmakuData;
    if (raw == null || raw.isEmpty) {
      return const {};
    }
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : const {};
    } catch (_) {
      return const {};
    }
  }

  void openNaviteAPP() async {
    final link = buildNativeAppLink(
      site.id,
      detail.value?.roomId,
      _danmakuArgsMap(),
    );
    if (link == null) {
      return;
    }
    try {
      await launchUrlString(
        link.nativeUrl,
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      Log.logPrint(e);
      AppOverlay.showToast("无法打开APP，将使用浏览器打开");
      await launchUrlString(link.webUrl, mode: LaunchMode.externalApplication);
    }
  }

  void resetRoom(Site site, String roomId) async {
    if (this.site == site && this.roomId == roomId) {
      return;
    }
    _superChatHistoryLoaded = false;
    // 防御兜底：即使直接调用 resetRoom，也先撤销录制意图并收尾，防止延写新房间。
    if (_isRecordingThisTile) {
      await _recordingService?.stopRecording(
        reason: RecordingStopReason.roomSwitched,
      );
    }
    timeShift.reset();
    // 离开的房间停止计时：观看时长现在按房间各记一份，不显式停掉它会一直累加。
    HistoryService.instance.stop(roomId: historyId);

    rxSite.value = site;
    rxRoomId.value = roomId;

    // 从「详情还没到」重新开始：旧房间的标题/头像/开播状态不能挂在新房间上。
    // 播放器区据此切回转圈态（见 `live_room_page.dart` 的 `buildMediaPlayer`），
    // 不必再靠整窗遮罩去遮住旧内容。
    detail.value = null;
    liveStatus.value = false;
    errorMsg.value = "";
    _playbackFailureFinalized = false;
    _activeBilibiliUrl = null;
    _activeBilibiliGeneration = null;

    // 与构造里的默认保持一致：抖音默认竖屏
    if (site.id == Constant.kDouyin) {
      isVertical.value = true;
    }

    // 清除全部消息
    liveDanmaku.stop();
    chatTranslator.reset();
    messages.clear();
    _chatEntrancePlayed.clear();
    _lastChatScrollOffset = null;
    _chatScrollTimer?.cancel();
    _chatScrollTimer = null;
    _chatScrollPending = false;
    _cancelChatFollowResume();
    // 换台要复位跟随：新房间的消息不会再触发滚动事件，暂停态留着会让聊天区
    // 停在该房间最旧一条、只能靠「最新」按钮救回来。
    disableAutoScroll.value = false;
    superChats.clear();
    danmakuController?.clear();
    // 表情包是分房间下发的，换房间后上一个房间的合成位图没有复用价值；
    // 但缓存是进程级共享的，多开时别的格子还在用，交给计数决定最后一个持有者才清。
    DanmakuEmoticonRenderer.releaseCache();
    DanmakuEmoticonRenderer.acquireCache();

    // 重新设置LiveDanmaku
    liveDanmaku = site.liveSite.getDanmaku();
    rustDanmakuMask.reset();
    // 换台后窗口计数归零，旧的合并展示项再也等不到 bump，直接丢弃
    _mergeEntries.clear();

    // 换台：先摘掉媒体会话并抑制重挂。`player.stop()` 会推一次 playing=false 的事件，
    // 不压住的话那一瞬间会用**旧房间**的标题与封面重新挂上去，而新房间的详情还在路上。
    _cancelActiveCdnFailover(CdnAutoSwitchOutcome.cancelledByExit);
    _playbackSelectionGeneration++;
    _stopPlaybackHealthMonitor();
    _originRecoveryStartedFor = null;
    _mediaSuppressed = true;
    await _mediaHandler?.detach(this);

    // 停止播放
    await player.stop();
    // 旧房间这一路的常亮持有到此为止：新房间起播时会重新 acquire。
    // 不释放的话，新房间加载失败会让常亮一直挂在一个播不出画面的页面上。
    ScreenAwakeService.instance.release(this);

    // 刷新信息
    loadData();
    HistoryService.instance.reset(historyId);
  }

  void copyErrorDetail() {
    final trace = errorStackTrace ?? (error is Error ? (error as Error).stackTrace : null);
    final sanitizedTrace = trace == null ? '' : LogSanitizer.redactText(trace.toString());
    Utils.copyToClipboard('''直播平台：${rxSite.value.name}
房间号：${rxRoomId.value}
错误信息：
${errorMessage ?? '未知错误'}
----------------
$sanitizedTrace''');
    AppOverlay.showToast("已复制错误信息");
  }

  // -------------------------------------------------------------- 系统媒体控制

  StreamSubscription<bool>? _playingSyncSubscription;
  StreamSubscription<bool>? _bufferingSyncSubscription;
  StreamSubscription<bool>? _completedSyncSubscription;
  StreamSubscription<dynamic>? _settingSyncSubscription;
  StreamSubscription<bool>? _awakeSubscription;

  /// 播放器已释放/正在收尾：此期间任何事件都不许再往媒体会话上写。
  ///
  /// `onClose` 里先置它再 `player.dispose()`——媒体会话的寿命和播放器的寿命并不同步，
  /// 少了这个位就会读到已释放的 platform。
  bool _mediaReleased = false;

  /// 换台抑制位：见 [resetRoom]。
  bool _mediaSuppressed = false;

  /// 「audio_service 初始化失败 / 当前平台没有实现」时是 null，下面整套逻辑随之空转。
  LivePlaybackAudioHandler? get _mediaHandler => LivePlaybackAudioHandler.maybeInstance;

  /// 通知权限只在本次运行里问一次（Android 13+）。默认开关是开的，没有这个入口
  /// 的话，默认值的用户永远走不到设置页里那次请求，通知栏就一直是空的。
  static bool _askedNotificationPermission = false;

  void initMediaControls() {
    // 副格不挂媒体会话：多开时四路争同一条通知只会互相顶掉。
    if (isSecondaryTile) {
      return;
    }
    _playingSyncSubscription = player.stream.playing.listen(
      (_) => syncMediaControls(),
    );
    _bufferingSyncSubscription = player.stream.buffering.listen(
      (_) => syncMediaControls(),
    );
    // 直播结束（EOS）时 mpv 只报 completed，`playing` 仍是 true：不接这一路的话
    // 通知会停在「正在播放」上，而声音早就没了。
    _completedSyncSubscription = player.stream.completed.listen(
      (_) => syncMediaControls(),
    );
    _settingSyncSubscription = EventBus.instance.listen(
      EventBus.kMediaControlsChanged,
      (event) {
        // 开与关都要立刻处理：流稳定时 playing/buffering 可以很久不跳，等下一次事件的
        // 话，用户在设置页关了开关、通知还挂在屏幕上。
        syncMediaControls();
      },
    );
  }

  /// 屏幕常亮订阅：起播即持有（[ScreenAwakeService]）。
  ///
  /// 副格也要订阅 —— 常亮是全局开关，多开时每一路各自持有一份，靠服务里的
  /// 引用计数决定何时真正熄灭，这里不能像通知那样只归主格。
  /// 只在 `playing=true` 时 acquire：`playing=false` 既可能是用户暂停，也可能
  /// 是断线重连的一跳，区分不了就不该在这里 release —— 释放只走
  /// [playbackPause] / [playbackStop] / [onClose] 与直播终态这些明确入口。
  void initScreenAwake() {
    _awakeSubscription = player.stream.playing.listen((playing) {
      if (playing) {
        ScreenAwakeService.instance.acquire(this, reason: 'playing');
      }
    });
  }

  /// 「此刻系统媒体控制该不该显示这一路、显示成什么样」的唯一入口。幂等。
  ///
  /// 移动端的媒体通知就是前台服务那条通知：这一项决定有没有通知栏/锁屏控制；
  /// 切后台是否继续出声另由「进入后台自动暂停」决定。
  void syncMediaControls() {
    if (_mediaReleased || _mediaSuppressed || isSecondaryTile) {
      return;
    }
    final handler = _mediaHandler;
    if (handler == null) {
      return;
    }
    if (!AppSettingsController.instance.mediaControls.value) {
      unawaited(handler.detach(this));
      return;
    }
    _ensureNotificationPermission();
    // attach 内部幂等：同一个实例重复挂载只等价于一次重推。
    handler.attach(this);
  }

  /// Android 13+ 不授权就看不见那条媒体通知（前台服务仍会跑，但没有控制入口）。
  /// 失败只记日志：拿不到权限不该挡住播放。
  void _ensureNotificationPermission() {
    if (!Platform.isAndroid || _askedNotificationPermission) {
      return;
    }
    // 只问一次：被拒或异常都不再重试，避免每次进直播间都弹。
    _askedNotificationPermission = true;
    unawaited(_requestNotificationPermission());
  }

  Future<void> _requestNotificationPermission() async {
    try {
      final status = await Permission.notification.request();
      if (!status.isGranted) {
        Log.d('系统媒体控制：通知权限未授予，通知栏里不会有控制入口');
      }
    } catch (e, st) {
      Log.e('系统媒体控制：请求通知权限失败 ($e)', st);
    }
  }

  /// 必须在 `player.dispose()` 之前调用（见 [onClose]）。
  Future<void> releaseMediaControls() async {
    _mediaReleased = true;
    _activeBilibiliUrl = null;
    _activeBilibiliGeneration = null;
    await _playingSyncSubscription?.cancel();
    await _bufferingSyncSubscription?.cancel();
    await _completedSyncSubscription?.cancel();
    await _settingSyncSubscription?.cancel();
    await _mediaHandler?.detach(this);
  }

  // ------------------------------------------------------ LivePlaybackTarget

  /// 房间的稳定身份，与历史记录/关注记录用的是同一个口径。
  @override
  String get playbackMediaId => historyId;

  @override
  String get playbackTitle => detail.value?.title ?? roomId;

  @override
  String get playbackArtist => detail.value?.userName ?? site.name;

  @override
  String get playbackAlbum => site.name;

  @override
  Uri? get playbackArtUri {
    final cover = detail.value?.cover ?? '';
    if (cover.isEmpty) {
      return null;
    }
    return Uri.tryParse(cover);
  }

  /// 未开播时在轮播的那段录像按点播处理。
  /// 详情还没拿到时按直播算——这是个直播 app，默认值该站在「直播」这边。
  @override
  bool get playbackIsLive => !(detail.value?.isRecord ?? false);

  @override
  bool get playbackPlaying => !_mediaReleased && player.state.playing && !player.state.completed;

  @override
  bool get playbackBuffering => !_mediaReleased && player.state.buffering;

  @override
  Future<void> playbackPlay() async {
    if (_mediaReleased) {
      return;
    }
    await player.play();
    // 从前台以外的入口（通知/锁屏/耳机键）起播时，常亮状态也得接回来，
    // 否则回到 app 会发现屏幕常亮早就掉了。
    ScreenAwakeService.instance.acquire(this, reason: 'playbackPlay');
  }

  @override
  Future<void> playbackPause() async {
    if (_mediaReleased) {
      return;
    }
    if (_blocksPauseOrSeekForRecording) {
      final ctx = AppRouter.maybeContext;
      if (ctx != null) {
        final shouldStop = await confirmStopRecordingIfActive(
          reasonHint: '录制期间限制暂停，请先停止并保存后再暂停观看。',
        );
        if (!shouldStop || _mediaReleased) {
          return;
        }
      } else {
        showCenterTip('录制期间无法暂停，请先停止并保存');
        return;
      }
    }
    await player.pause();
    // 用户/系统明确暂停：这一路不再需要常亮（多开时其余路各自持有，不受影响）。
    ScreenAwakeService.instance.release(this);
  }

  /// 通知里的「停止」= 暂停出声 + 撤掉通知与前台服务。
  ///
  /// 不是 `player.stop()`：EOS 会把 completed 推给 [mediaEnd]，那套「播放结束就重连
  /// /换线路」的自愈逻辑会把「停止」当成一次意外断流，立刻又把流拉起来。
  @override
  Future<void> playbackStop() async {
    if (_mediaReleased) {
      return;
    }
    if (_blocksPauseOrSeekForRecording) {
      final shouldStop = await confirmStopRecordingIfActive(
        reasonHint: '停止播放前需要停止录制并保存当前分段。',
      );
      if (!shouldStop || _mediaReleased) {
        return;
      }
    }
    await player.pause();
    ScreenAwakeService.instance.release(this);
  }

  @override
  Future<void> playbackPauseFromSystem() async {
    if (_mediaReleased) {
      return;
    }
    // 系统强制中断（来电、抢焦点、拔耳机）：无法拦截，先尽力封存当前段再暂停。
    if (_isRecordingThisTile) {
      await _recordingService?.onStreamInterrupted(
        tileId: tileId,
        confirmedOffline: false,
      );
    }
    await player.pause();
    ScreenAwakeService.instance.release(this);
  }

  @override
  Future<void> playbackStopFromSystem() async {
    if (_mediaReleased) {
      return;
    }
    // 系统明确停止（通知停止键、任务划掉）：撤销续录意图并完成收尾。
    if (_isRecordingThisTile) {
      await _recordingService?.stopRecording(
        reason: RecordingStopReason.systemStop,
      );
    }
    await player.pause();
    ScreenAwakeService.instance.release(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    // Android 12+ 在后台起前台服务会抛异常，而 audio_service 那边没兜（原因见
    // LivePlaybackAudioHandler.appInForeground）。把这个状态递给 handler，
    // 由它决定这一刻敢不敢把 playing 报成 true。
    _mediaHandler?.appInForeground = state == AppLifecycleState.resumed;

    if (state == AppLifecycleState.paused) {
      final ctx = AppRouter.maybeContext;
      var height = ctx != null ? MediaQuery.of(ctx).padding.top : 0.0;
      Log.d("当前状态栏高度$height");
      Log.d("进入后台");
      //进入后台，关闭弹幕
      danmakuController?.clear();
      isBackground = true;
    } else
    //返回前台
    if (state == AppLifecycleState.resumed) {
      // update();
      final ctx = AppRouter.maybeContext;
      var height = ctx != null ? MediaQuery.of(ctx).padding.top : 0.0;
      Log.d("当前状态栏高度$height");
      Log.d("返回前台");
      danmakuController?.resume();
      isBackground = false;
      unawaited(SystemPlaybackHud.refresh());
      // 回前台补一次：在后台被那道闸压住的 playing=true 现在可以正常发出去了。
      syncMediaControls();
    }
  }

  @override
  void onClose() {
    if (!isSecondaryTile && AppOverlay.hasRightPanel) {
      Utils.hideRightDialog();
    }
    if (_isRecordingThisTile) {
      unawaited(
        _recordingService?.stopRecording(
          reason: RecordingStopReason.targetClosed,
        ),
      );
    }
    timeShift.dispose();
    WidgetsBinding.instance.removeObserver(this);
    // 这一路的常亮持有随房间一起释放；多开时其余路的常亮由服务里的计数保住。
    ScreenAwakeService.instance.release(this);
    _awakeSubscription?.cancel();
    // 离开直播间必须让通知与前台服务一起消失。必须排在 super.onClose() 之前——
    // 那边会 `player.dispose()`，晚一步 handler 就会读到已释放的播放器。
    unawaited(releaseMediaControls());
    scrollController.removeListener(scrollListener);
    autoExitTimer?.cancel();
    _cancelActiveCdnFailover(CdnAutoSwitchOutcome.cancelledByExit);
    _cdnWarmTimer?.cancel();
    _cdnSupplementTimer?.cancel();
    _prefetchTimer?.cancel();
    _originRecoveryStartedFor = null;
    _stopPlaybackHealthMonitor();
    _firstPlaySub?.cancel();
    _firstPlayFallback?.cancel();
    danmakuTimer?.cancel();
    _chatScrollTimer?.cancel();
    _cancelChatFollowResume();
    _chatTranslateLangWorker?.dispose();
    _chatTranslateModelWorker?.dispose();
    _proxyChangedSub?.cancel();
    chatTranslator.dispose();
    HistoryService.instance.stop(roomId: historyId);

    liveDanmaku.stop();
    danmakuController = null;
    // 续流中转会话随这一路一起回收：断开上游连接，避免退出后还在偷偷拉流。
    _releaseRelaySessions();
    // 直接退出直播间不经过 resetRoom，这里补一次：表情是分房间下发的，
    // 留在静态缓存里的源图句柄与合成位图出房间后就没有复用价值了。
    DanmakuEmoticonRenderer.releaseCache();
    rustDanmakuMask.dispose();
    super.onClose();
  }
}

class _FreshDouyinPlayback {
  const _FreshDouyinPlayback({
    required this.detail,
    required this.qualities,
    required this.qualityIndex,
    required this.play,
    required this.lines,
    required this.lineIndex,
  });

  final LiveRoomDetail detail;
  final List<LivePlayQuality> qualities;
  final int qualityIndex;
  final LivePlayUrl play;
  final List<LivePlayLine> lines;
  final int lineIndex;
}

/// 合并模式的一条展示项：消息对象（计数原地改写）+ 最后命中时间（用于清窗）
class _DanmakuMergeEntry {
  _DanmakuMergeEntry(this.message) : lastSeen = DateTime.now();

  final LiveMessage message;
  DateTime lastSeen;
}

/// 「自定义缩放比例」表单：自己持有并释放两个输入控制器。
class _AspectRatioFormBody extends StatefulWidget {
  const _AspectRatioFormBody({required this.room, required this.onDismiss});

  final LiveRoomController room;
  final VoidCallback onDismiss;

  @override
  State<_AspectRatioFormBody> createState() => _AspectRatioFormBodyState();
}

class _AspectRatioFormBodyState extends State<_AspectRatioFormBody> {
  late final TextEditingController _width = TextEditingController(
    text: AppSettingsController.instance.aspectWidth.value.toString(),
  );
  late final TextEditingController _height = TextEditingController(
    text: AppSettingsController.instance.aspectHeight.value.toString(),
  );

  @override
  void dispose() {
    _width.dispose();
    _height.dispose();
    super.dispose();
  }

  void _submit() {
    final room = widget.room;
    final w = int.tryParse(_width.text) ?? 16;
    final h = int.tryParse(_height.text) ?? 9;
    if (w <= 0 || h <= 0) return;
    AppSettingsController.instance.setAspectWidth(w);
    AppSettingsController.instance.setAspectHeight(h);
    AppSettingsController.instance.setAspectByUser(w / h);
    if (room.multiPlay.isActive) {
      // 多开里与单选列表同一口径：只把本格切到自定义模式。
      // 全局 scaleMode 不动——否则从这一格改比例，会把所有没有覆盖值的格子一起换走。
      room.setTileScaleMode(5);
    } else {
      // 写全局前先清掉会话期覆盖值，否则本格有效值仍被旧覆盖主导，「确定」看不见效果。
      room.scaleModeOverride.value = null;
      AppSettingsController.instance.setScaleMode(5);
      room.updateScaleMode();
    }
    widget.onDismiss();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: AppStyle.edgeInsetsH16,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppStyle.vGap12,
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("宽", style: AppTextStyle.caption1.of(context)),
                    AppStyle.vGap4,
                    TextField(
                      controller: _width,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(hintText: "宽"),
                    ),
                  ],
                ),
              ),
              AppStyle.hGap12,
              const Text("x", style: TextStyle(fontSize: 18)),
              AppStyle.hGap12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("高", style: AppTextStyle.caption1.of(context)),
                    AppStyle.vGap4,
                    TextField(
                      controller: _height,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(hintText: "高"),
                    ),
                  ],
                ),
              ),
            ],
          ),
          AppStyle.vGap12,
          FilledButton(onPressed: _submit, child: const Text("确定")),
        ],
      ),
    );
  }
}

/// 当前主播弹幕／用户屏蔽面板：自己持有并释放输入控制器。
class _FollowBlockShieldBody extends StatefulWidget {
  const _FollowBlockShieldBody({required this.room, required this.blockWords});

  final LiveRoomController room;
  final bool blockWords;

  @override
  State<_FollowBlockShieldBody> createState() => _FollowBlockShieldBodyState();
}

class _FollowBlockShieldBodyState extends State<_FollowBlockShieldBody> {
  final TextEditingController _keyword = TextEditingController();

  @override
  void dispose() {
    _keyword.dispose();
    super.dispose();
  }

  void _add() {
    if (_keyword.text.isEmpty) {
      AppOverlay.showToast("请输入${widget.blockWords ? "关键词" : "用户名"}");
      return;
    }
    widget.room.addCurBlockWord(_keyword.text.trim());
    _keyword.text = "";
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    final blockWords = widget.blockWords;
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: AppStyle.edgeInsetsA12,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _keyword,
                autocorrect: false,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  hintText: "请输入${blockWords ? "关键词" : "用户名"}",
                ),
                onSubmitted: (e) {
                  _add();
                },
              ),
            ),
            AppStyle.hGap8,
            FilledButton(
              onPressed: _add,
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(AppIcons.add, size: 16),
                  SizedBox(width: 4),
                  Text("添加"),
                ],
              ),
            ),
          ],
        ),
        AppStyle.vGap12,
        Obx(() {
          final block = room.followUserBlock.value;
          final len = block == null ? 0 : (blockWords ? block.blockWords.length : block.blockAccounts.length);
          return Text(
            "已添加${len.humanizedCount(locale: 'zh_CN')}个${blockWords ? "关键词" : "用户"}（点击移除）",
            style: AppTextStyle.footnote.of(context).copyWith(
                  color: context.colorScheme.onSurfaceVariant,
                ),
          );
        }),
        AppStyle.vGap12,
        Obx(() {
          final block = room.followUserBlock.value;
          if (block == null) {
            return const SizedBox.shrink();
          }

          final List<({String label, VoidCallback onTap})> items = blockWords
              ? block.blockWords
                  .map(
                    (item) => (
                      label: item,
                      onTap: () => room.delCurBlockWord(item),
                    ),
                  )
                  .toList()
              : block.blockAccounts
                  .map(
                    (item) => (
                      label: item.name,
                      onTap: () => room.delCurBlockAccount(item.name),
                    ),
                  )
                  .toList();

          return Wrap(
            runSpacing: 12,
            spacing: 12,
            children: items
                .map(
                  (item) => PressSurface(
                    fill: AppPalette.transparent,
                    shape: AppShape.full,
                    onPressed: item.onTap,
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: context.colorScheme.outlineVariant),
                        borderRadius: AppStyle.radius24,
                      ),
                      padding: AppStyle.edgeInsetsH12.copyWith(
                        top: 4,
                        bottom: 4,
                      ),
                      child: Text(
                        item.label,
                        style: AppTextStyle.subheadline.of(context),
                      ),
                    ),
                  ),
                )
                .toList(),
          );
        }),
      ],
    );
  }
}
