import 'package:simple_live_app/modules/live_room/multi_play/multi_play_session.dart';

import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageFilter, clampDouble;

import 'package:floating/floating.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:lottie/lottie.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:prism_ui/tab_view.dart' as prism_tab;
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/modules/live_room/chat_emoticon_span.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/multi_play/multi_play_grid.dart';
import 'package:simple_live_app/models/layout/multi_play_layout.dart';
import 'package:simple_live_app/modules/live_room/multi_play/multi_play_selection.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_bar.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_surfaces.dart';
import 'package:simple_live_app/modules/live_room/player/player_controls.dart';
import 'package:simple_live_app/modules/live_room/player/player_fit.dart';
import 'package:simple_live_app/modules/live_room/player/player_shortcuts.dart';
import 'package:simple_live_app/modules/live_room/player/recording_ui.dart';
import 'package:simple_live_app/models/layout/sidebar_layout.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/recording/recording_service.dart';
import 'package:simple_live_app/services/translation/chat_translation_filter.dart';
import 'package:simple_live_app/services/translation/chat_translation_models.dart';
import 'package:simple_live_app/services/translation/chat_translation_service.dart';
import 'package:simple_live_app/widgets/desktop_refresh_button.dart';
import 'package:simple_live_app/widgets/follow_user_item.dart';
import 'package:simple_live_app/widgets/keep_alive_wrapper.dart';
import 'package:simple_live_app/widgets/status/app_loadding_widget.dart';
import 'package:simple_live_app/widgets/net_image.dart';
import 'package:simple_live_app/widgets/prism_floating_tab_bar.dart';
import 'package:simple_live_app/widgets/prism_glass_motion.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/prism_refresh_view.dart';
import 'package:simple_live_app/widgets/settings/m3e_segmented_group.dart';
import 'package:simple_live_app/widgets/settings/settings_action.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';
import 'package:simple_live_app/widgets/settings/settings_menu.dart';
import 'package:simple_live_app/widgets/settings/settings_number.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';
import 'package:simple_live_app/widgets/settings/settings_switch.dart';
import 'package:simple_live_app/widgets/superchat_card.dart';
import 'package:livecore/livecore.dart';

class LiveRoomRoute extends GetView<LiveRoomSessionController> {
  const LiveRoomRoute({super.key});

  @override
  Widget build(BuildContext context) {
    final session = controller.session;
    return Obx(() => LiveRoomPage(primary: session.page));
  }
}

class LiveRoomPage extends GetView<LiveRoomController> {
  const LiveRoomPage({super.key, this.primary});
  final LiveRoomController? primary;

  @override
  LiveRoomController get controller => primary ?? super.controller;

  /// 底栏按钮的文字样式。
  ///
  /// 与桌面播放条带／全屏顶栏共用 `player_action_bar.dart` 里那一份来源：
  /// 这个 getter 原先是本文件的私有实现，跨不到播放器那边，于是条带与页面各写一份、
  /// 字族逻辑也可能漂移。现在两处都走同一个公共 helper（见 `playerToolbarTextStyle`），
  /// 包括它带上的 ⚠️ 字族覆盖陷阱说明。
  static TextStyle get _toolbarTextStyle => playerToolbarTextStyle();

  @override
  Widget build(BuildContext context) {
    final page = Obx(() {
      if (!controller.multiPlay.isActive && controller.loadError.value) {
        final scheme = context.colorScheme;
        return PrismPageScaffold(
          title: "直播间加载失败",
          body: Center(
            child: Padding(
              padding: AppStyle.edgeInsetsA20,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Container(
                  padding: AppStyle.edgeInsetsA24,
                  decoration: BoxDecoration(
                    color: SurfaceLevel.card.colorOf(scheme),
                    borderRadius: AppRadius.md,
                    border: Border.all(
                      color: scheme.outlineVariant.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LottieBuilder.asset(
                        'assets/lotties/error.json',
                        height: 140,
                        repeat: false,
                      ),
                      Text(
                        "直播间加载失败",
                        textAlign: TextAlign.center,
                        style: AppTextStyle.headline.of(context).copyWith(fontWeight: FontWeight.w600),
                      ),
                      AppStyle.vGap4,
                      Text(
                        controller.errorMessage ?? "未知错误",
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      AppStyle.vGap4,
                      Text(
                        "${controller.rxSite.value.id} · ${controller.rxRoomId.value}",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                          fontFeatures: kTabularFigures,
                        ),
                      ),
                      AppStyle.vGap16,
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          FilledButton(
                            onPressed: controller.copyErrorDetail,
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Remix.file_copy_line, size: 18),
                                SizedBox(width: 6),
                                Text("复制信息", maxLines: 1, softWrap: false),
                              ],
                            ),
                          ),
                          FilledButton(
                            onPressed: controller.refreshRoom,
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Remix.refresh_line, size: 18),
                                SizedBox(width: 6),
                                Text("刷新", maxLines: 1, softWrap: false),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }
      if (controller.fullScreenState.value) {
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (e, r) {
            if (AppOverlay.hasRightPanel) {
              unawaited(Utils.hideRightDialogAsync());
              return;
            }
            controller.exitFull();
          },
          child: Surface(
            color: AppPalette.black,
            child: buildLiveRoomVideoArea(),
          ),
        );
      } else {
        return buildPageUI();
      }
    });
    if (!Platform.isAndroid) {
      return page;
    }
    return StreamBuilder<PiPStatus>(
      stream: controller.pip.pipStatusStream,
      initialData: PiPStatus.disabled,
      builder: (context, snapshot) =>
          snapshot.data == PiPStatus.enabled ? buildMediaPlayer(systemManagedControls: true) : page,
    );
  }

  /// 聊天区、底部操作与各弹窗跟随的那一路：多开时是聚焦格，单画面时就是页面主格。
  ///
  /// 视频区不用它——单画面的 `Video` 恒绑页面主格自己的控制器，多开时视频区是网格。
  LiveRoomController get room => controller.focused;

  /// 页面骨架。**只有这一套**，多开不在这里另开分支。
  ///
  /// 形态沿用上游master 的两分支（portrait→Column、landscape→Row），多开只影响
  /// 两件事，别的都与单画面逐字同源：
  /// ① 视频区内容换成网格（见 [buildLiveRoomVideoArea]，与平台无关）；
  /// ② 侧栏/竖屏正文区**不画资料表**（见 [buildChatColumn]）。
  ///
  /// WHY 不再保留「多开横屏＝全屏骨架」那条独立分支：它与 [buildTabletUI] 长得
  /// 几乎一样，只是砍掉了 AppBar 与侧栏，代价却是一整条重复的容器代码。加上
  /// 悬浮聊天按钮 + 底部抽屉那套容器，页面净增 300 余行、同一份「资料表 + 四
  /// 个Tab」被写了两遍。移动端本来就有侧栏内容的可复用形态，抽屉是重复发明。
  Widget buildPageUI() {
    final page = PrimaryScrollController(
      controller: controller.scrollController,
      child: OrientationBuilder(
        builder: (context, orientation) {
          return PrismPageScaffold(
            titleWidget: Obx(
              () => Text(
                room.detail.value?.title ?? "直播间",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            actions: buildAppbarActions(orientation: orientation),
            body: PrimaryScrollController.none(
              child: orientation == Orientation.portrait ? buildPhoneUI(context) : buildTabletUI(context),
            ),
          );
        },
      ),
    );
    // 多开时返回键的第一段只关掉其余几路（若含录制格先确认）；
    // 单画面录制中返回也需先确认是否停止并保存。
    return Builder(
      builder: (context) => Obx(() {
        final multiActive = controller.multiPlay.isActive;
        final rec = Get.isRegistered<RecordingService>() ? RecordingService.instance : null;
        final singleRecording = !multiActive && rec != null && rec.snapshot.value.isRecordingTile(controller.tileId);
        if (!multiActive && !singleRecording) {
          return page;
        }
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) {
              return;
            }
            if (AppOverlay.hasRightPanel) {
              unawaited(Utils.hideRightDialogAsync());
              return;
            }
            if (multiActive) {
              controller.multiPlay.confirmAndCloseAllTiles();
            } else {
              controller
                  .confirmStopRecordingIfActive(
                reasonHint: '退出直播间前需要停止录制并保存当前分段。',
              )
                  .then((ok) {
                if (ok && context.mounted) {
                  Navigator.of(context).pop();
                }
              });
            }
          },
          child: page,
        );
      }),
    );
  }

  /// 竖屏骨架：`视频区 → 资料表 → 聊天区 → 底栏`。多开只改两处，且都与单画面同源：
  /// 视频区换成按格数定高的网格、去掉资料表。
  ///
  /// WHY 竖屏多开要让视频区自己定高、不再锁 16/9：360 宽的手机那条 16/9 只有
  /// ≈202px 高，两格上下叠每格剩 ~97px，够不到 `kMultiPlayMinTileHeight`(135)，
  /// 布局引擎会把多开直接折成一格。行数传**实际路数**而不是写死 2——写死时
  /// 三、四路会按两格的高度硬排，每格都低于下限而被折叠。
  Widget buildPhoneUI(BuildContext context) {
    final multiPlay = controller.multiPlay;
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, stageConstraints) {
              return Obx(() {
                final active = multiPlay.isActive;
                final chatVisible = controller.sidebarVisible.value;
                final size = MediaQuery.sizeOf(context);
                final stageHeight = stageConstraints.maxHeight;
                // 单画面：16/9 条带。多开：按格数定高，夹不出来（屏太矮）时退回 16/9 ——
                // 此时网格会被引擎折成 1 格，比硬排几格各自低于下限要好。
                final desiredVideoHeight = !active
                    ? stageConstraints.maxWidth * 9 / 16
                    : (resolvePortraitVideoHeight(
                          screenW: size.width,
                          screenH: size.height,
                          rows: multiPlay.slots.length,
                        ) ??
                        stageConstraints.maxWidth * 9 / 16);
                final expandedVideoHeight = desiredVideoHeight.clamp(0.0, stageHeight).toDouble();
                final expandedChatHeight = (stageHeight - expandedVideoHeight).clamp(0.0, stageHeight).toDouble();

                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Column(
                      children: [
                        Expanded(child: buildLiveRoomVideoArea()),
                        CollapsiblePanel(
                          axis: Axis.vertical,
                          visible: chatVisible,
                          extent: expandedChatHeight,
                          child: buildChatColumn(context),
                        ),
                      ],
                    ),
                    // 窄屏竖屏非全屏时 OSD 不放在视频区里：通栏表单一进 16:9 条带就会
                    // 把整块画面盖住。聊天展开时下移到视频下沿，只盖聊天区；收起后
                    // 放开至 0（面板自身贴底），避免矮竖屏窗口下高度受限。
                    // 多开保持原样（格子没有完整播放控件，页面也不替它出 OSD）。
                    if (!active)
                      Positioned.fill(
                        top: chatVisible ? expandedVideoHeight : 0,
                        child: SafeArea(
                          top: false,
                          left: false,
                          right: false,
                          child: buildPageOsdOverlay(context, controller),
                        ),
                      ),
                  ],
                );
              });
            },
          ),
        ),
        buildBottomActions(context),
      ],
    );
  }

  /// 横屏骨架：左视频、右聊天栏。侧栏宽度可拖拽（约束见 [sidebar_layout]），
  /// 也能从 AppBar 整块收起/展开；底栏是一条跨整窗的单行。
  ///
  /// 分隔条**不占布局宽度**：它浮在视频与侧栏的交界线上（Stack 叠层），
  /// 竖线正好落在交界处。以前它作为 Row 的第三个孩子占 12px，竖线画在这 12px
  /// 的中间——于是视频右边到竖线、竖线到侧栏各空出 6px，两段都跟侧栏同色，
  /// 看起来就是聊天面板白白向左边溢出、没有贴着分隔线。
  Widget buildTabletUI(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Obx(() {
          final settings = AppSettingsController.instance;
          final sidebarVisible = controller.sidebarVisible.value;
          // 分隔条已改成叠层，可用宽不必再扣掉它，视频区的 320 下限才是真的。
          final sidebarWidth = resolveLiveRoomSidebarWidth(
            desired: settings.roomSidebarWidth.value,
            availableWidth: constraints.maxWidth,
          );
          return Column(
            children: [
              Expanded(
                child: Stack(
                  // 展开而不是默认的 loose：Row 要拿到整块高度，否则 Stack
                  // 会按 Row 的内容高度收缩，视频区/侧栏下方留出一条空带。
                  fit: StackFit.expand,
                  children: [
                    Row(
                      children: [
                        Expanded(child: buildLiveRoomVideoArea()),
                        CollapsibleSidebar(
                          visible: sidebarVisible,
                          width: sidebarWidth,
                          child: SettingsNumberSliderScope(
                            inline: true,
                            child: buildChatColumn(context),
                          ),
                        ),
                      ],
                    ),
                    // 热区横跨交界线（左右各半），竖线正好压在交界上；
                    // 侧栏内容从交界线开始，中间不再夹一段空带。
                    // 收起后没有交界线可拖：这颗按钮会跟着面板一起消失，
                    // 展开入口留在 AppBar（见 buildAppbarActions）。
                    if (sidebarVisible)
                      Positioned(
                        top: 0,
                        bottom: 0,
                        right: sidebarWidth - kLiveRoomSidebarHandleWidth / 2,
                        width: kLiveRoomSidebarHandleWidth,
                        child: _SidebarResizeHandle(
                          width: sidebarWidth,
                          onWidthChanged: (width) {
                            // 拖动期间只改内存值：每个像素写一次 Hive 既没必要也卡。
                            settings.setRoomSidebarWidth(width, persist: false);
                          },
                          onWidthChangeEnd: () {
                            // 松手才落盘；多开下限按新的侧栏宽度重算。
                            settings.setRoomSidebarWidth(
                              settings.roomSidebarWidth.value,
                            );
                            if (controller.multiPlay.isActive) {
                              controller.multiPlay.refreshWindowFloor();
                            }
                          },
                        ),
                      ),
                  ],
                ),
              ),
              buildTabletBottomBar(context),
            ],
          );
        });
      },
    );
  }

  /// 横屏底栏：`刷新／关注 → 余量 → 分享／浏览器打开`，与 DEV 分支同一条整行。
  Widget buildTabletBottomBar(BuildContext context) {
    final scheme = context.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: SurfaceLevel.card.colorOf(scheme),
        border: Border(
          top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.45)),
        ),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 6,
      ).copyWith(bottom: AppStyle.bottomBarHeightOf(context) + 6),
      child: Row(
        children: [
          _toolbarActionButton(
            onPressed: () => room.refreshRoom(),
            icon: Remix.refresh_line,
            label: "刷新",
          ),
          AppStyle.hGap8,
          Obx(
            () => room.followed.value
                ? _toolbarPillButton(
                    onPressed: () {
                      AppHaptics.light();
                      room.removeFollowUser();
                    },
                    backgroundColor: scheme.surfaceContainerHighest,
                    foregroundColor: scheme.onSurface,
                    icon: Remix.heart_fill,
                    iconColor: scheme.primary,
                    label: "取消关注",
                  )
                : _toolbarPillButton(
                    onPressed: () {
                      AppHaptics.light();
                      room.followUser();
                    },
                    backgroundColor: scheme.secondaryContainer,
                    foregroundColor: scheme.onSecondaryContainer,
                    icon: Remix.heart_line,
                    label: "关注",
                  ),
          ),
          const Expanded(child: Center()),
          ..._buildTabletRightActions(),
        ],
      ),
    );
  }

  Widget _toolbarActionButton({
    required VoidCallback onPressed,
    required IconData icon,
    required String label,
    bool expandLabel = false,
  }) {
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: 6),
        if (expandLabel)
          Flexible(child: _buildSingleLineButtonLabel(label))
        else
          Text(label, maxLines: 1, softWrap: false),
      ],
    );
    return PressSurface(
      fill: AppPalette.transparent,
      shape: AppShape.full,
      onPressed: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: DefaultTextStyle.merge(style: _toolbarTextStyle, child: content),
      ),
    );
  }

  Widget _toolbarPillButton({
    required VoidCallback onPressed,
    required Color backgroundColor,
    required Color foregroundColor,
    required IconData icon,
    Color? iconColor,
    required String label,
    bool expandLabel = false,
  }) {
    return ElasticPress(
      child: ElasticHover(
        child: PressSurface(
          fill: backgroundColor,
          shape: AppShape.full,
          onPressed: onPressed,
          child: SizedBox(
            height: 40,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 18, color: iconColor ?? foregroundColor),
                  const SizedBox(width: 6),
                  if (expandLabel)
                    Flexible(
                      child: DefaultTextStyle.merge(
                        style: _toolbarTextStyle.copyWith(color: foregroundColor),
                        child: _buildSingleLineButtonLabel(label),
                      ),
                    )
                  else
                    Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      style: _toolbarTextStyle.copyWith(color: foregroundColor),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 底栏右侧的两个动作：分享 + 浏览器打开/复制链接。
  List<Widget> _buildTabletRightActions() {
    return [
      _toolbarActionButton(
        onPressed: () => room.share(),
        icon: Remix.share_line,
        label: "分享",
      ),
      (Platform.isWindows || Platform.isLinux)
          ? _toolbarActionButton(
              onPressed: () => room.visitWebLive(),
              icon: Remix.chrome_fill,
              label: "浏览器打开",
            )
          : _toolbarActionButton(
              onPressed: () => room.copyUrl(),
              icon: Remix.file_copy_line,
              label: "复制链接",
            ),
    ];
  }

  /// 侧栏跟随提示：聊天/SC 跟着聚焦格走这件事在界面上本来完全无形，
  /// 这里给一行短状态（`① 主播名 · 侧栏跟随`）。只在真的多开时出现——
  /// 单画面没有「跟谁」的问题，摆一行状态反而是噪音。
  Widget buildSidebarFollowHint(BuildContext context) {
    if (Platform.isAndroid || Platform.isIOS) {
      return const SizedBox.shrink();
    }
    final scheme = context.colorScheme;
    return Obx(() {
      final session = controller.multiPlay;
      if (!session.isActive) {
        return const SizedBox.shrink();
      }
      final slot = session.focusedSlot.value.clamp(0, session.slots.length - 1);
      final name = session.slots[slot].detail.value?.userName;
      return Container(
        width: double.infinity,
        color: scheme.primary.withValues(alpha: 0.12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Container(
              width: 18,
              height: 18,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.primary,
                shape: BoxShape.circle,
              ),
              child: Text(
                "${slot + 1}",
                style: TextStyle(
                  fontSize: 11,
                  height: 1,
                  fontWeight: FontWeight.w600,
                  color: scheme.onPrimary,
                ),
              ),
            ),
            AppStyle.hGap8,
            Flexible(
              child: Text(
                (name == null || name.isEmpty) ? "第${slot + 1}路" : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
              ),
            ),
            Text(
              " · 侧栏跟随",
              style: TextStyle(fontSize: 12, color: scheme.primary),
            ),
          ],
        ),
      );
    });
  }

  Widget buildMediaPlayer({bool systemManagedControls = false}) {
    // 读本格**有效**的画面尺寸（按格覆盖优先，否则全局）：`updateScaleMode()`、
    // `MultiPlaySession.tileAspect()` 用的都是有效值，这里若读全局，三方就各说各话——
    // 带着按格覆盖进单画面时，`Video` 的初始参数会静默把画面翻回全局档（下次重建生效）。
    final fit = resolvePlayerFit(controller.effectiveScaleMode);
    return Stack(
      children: [
        Video(
          key: controller.globalPlayerKey,
          controller: controller.videoController,
          pauseUponEnteringBackgroundMode: controller.pauseOnBackground,
          resumeUponEnteringForegroundMode: controller.pauseOnBackground,
          controls: (state) => playerVideoControls(
            state,
            controller,
            systemManagedControls: systemManagedControls,
          ),
          aspectRatio: fit.aspectRatio,
          fit: fit.fit,
          // 自己实现
          wakelock: false,
        ),
        // 三态与多开格同序（见 `multi_play_tile.dart` 的 `_buildStates`）：
        // 详情未到 → 加载浮层；在播 → 什么都不画；有详情但未开播 → 文案。
        // 加载浮层与起播缓冲是同一个 [PlayerLoadingOverlay]，交接时看不出换了个东西。
        Obx(() {
          if (controller.detail.value == null) {
            return const PlayerLoadingOverlay();
          }
          if (!controller.liveStatus.value) {
            return const Center(
              child: Text(
                "未开播",
                style: TextStyle(fontSize: 16, color: AppPalette.white),
              ),
            );
          }
          return const SizedBox.shrink();
        }),
        Positioned(
          top: 10,
          left: 12,
          child: SafeArea(
            bottom: false,
            right: false,
            child: RecordingStatusBadge(
              tileId: controller.tileId,
              onTap: () => showRecordingControlPanel(controller: controller),
            ),
          ),
        ),
      ],
    );
  }

  /// 视频区：单画面走 [buildMediaPlayer]，多画面渲染网格（支持桌面端及移动端）。
  /// 键盘快捷键挂在此层，统一覆盖窗口化、全屏、平板及多开视图；Android 小窗不经过此处。
  Widget buildLiveRoomVideoArea() {
    return PlayerShortcuts(
      controller: controller,
      child: Obx(
        () => controller.multiPlay.isActive ? buildMultiPlayGrid(controller) : buildMediaPlayer(),
      ),
    );
  }

  /// 侧栏／竖屏正文区那一列：`跟随提示 → 资料表 → 聊天区（四Tab）`。
  ///
  /// 侧栏（[buildTabletUI]）与竖屏（[buildPhoneUI]）**共用这一个方法**，这是
  /// 「只有一套骨架」的关键：两处的差别只剩资料表在不在，聊天那四个 Tab 永远
  /// 走同一份 [buildMessageArea]、同样跟随聚焦格（`room` getter）。
  ///
  /// 多开时去掉资料表：那一份信息（头像/昵称/平台/人气）在每格的信息胶囊里
  /// 已经有了，纵向再摆一张是重复，还会把聊天区往下挤。跟随提示保留——多开
  /// 下面板跟着哪一路走是整个多开最不容易在界面上看出来的行为。
  Widget buildChatColumn(BuildContext context) {
    return Obx(() {
      final active = controller.multiPlay.isActive;
      return Column(
        children: [
          if (!active) ...[
            buildSidebarFollowHint(context),
            buildUserProfile(context),
          ],
          buildMessageArea(context),
        ],
      );
    });
  }

  Widget buildUserProfile(BuildContext context) {
    final scheme = context.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: SurfaceLevel.card.colorOf(scheme),
        border: Border(
          top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.35)),
          bottom: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.35),
          ),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Obx(
        () => Row(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            Tooltip(
              message: "查看主播详情",
              child: PressSurface(
                key: const ValueKey("live-room-anchor-avatar"),
                fill: AppPalette.transparent,
                shape: AppShape.full,
                onPressed: room.showAnchorDetail,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: scheme.outlineVariant.withValues(alpha: 0.6),
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: NetImage(
                    room.detail.value?.userAvatar ?? "",
                    width: 46,
                    height: 46,
                    borderRadius: 23,
                  ),
                ),
              ),
            ),
            AppStyle.hGap12,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    room.detail.value?.userName ?? "",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                  AppStyle.vGap4,
                  Row(
                    children: [
                      Image.asset(room.site.logo, width: 16, height: 16),
                      AppStyle.hGap4,
                      Flexible(
                        child: Text(
                          room.site.name,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            AppStyle.hGap12,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: scheme.tertiaryContainer.withValues(alpha: 0.72),
                borderRadius: AppRadius.full,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Remix.fire_fill,
                    size: 16,
                    color: scheme.onTertiaryContainer,
                  ),
                  AppStyle.hGap4,
                  Text(
                    Utils.onlineToString(room.detail.value?.online ?? 0),
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: scheme.onTertiaryContainer,
                      fontFeatures: kTabularFigures,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSingleLineButtonLabel(String text) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, maxLines: 1, softWrap: false),
    );
  }

  Widget buildBottomActions(BuildContext context) {
    final scheme = context.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: SurfaceLevel.card.colorOf(scheme),
        border: Border(
          top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.45)),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        10,
        6,
        10,
        AppStyle.bottomBarHeightOf(context) + 6,
      ),
      child: Row(
        children: [
          // 关注按钮在已关注态显示 4 字「取消关注」，刷新/分享恒为 2 字；
          // 按 4:3:3 分配宽度并收紧水平内边距，窄屏与较宽中文字体下也不换行。
          Expanded(
            flex: 4,
            child: Obx(
              () => room.followed.value
                  ? _toolbarPillButton(
                      onPressed: () {
                        AppHaptics.light();
                        room.removeFollowUser();
                      },
                      backgroundColor: scheme.surfaceContainerHighest,
                      foregroundColor: scheme.onSurface,
                      icon: Remix.heart_fill,
                      iconColor: scheme.primary,
                      label: "取消关注",
                      expandLabel: true,
                    )
                  : _toolbarPillButton(
                      onPressed: () {
                        AppHaptics.light();
                        room.followUser();
                      },
                      backgroundColor: scheme.secondaryContainer,
                      foregroundColor: scheme.onSecondaryContainer,
                      icon: Remix.heart_line,
                      label: "关注",
                      expandLabel: true,
                    ),
            ),
          ),
          AppStyle.hGap8,
          Expanded(
            flex: 3,
            child: _toolbarActionButton(
              onPressed: () => room.refreshRoom(),
              icon: Remix.refresh_line,
              label: "刷新",
              expandLabel: true,
            ),
          ),
          Expanded(
            flex: 3,
            child: _toolbarActionButton(
              onPressed: () => room.share(),
              icon: Remix.share_line,
              label: "分享",
              expandLabel: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget buildMessageArea(BuildContext context) {
    return Expanded(
      child: _ChatTabs(
        page: controller,
        room: room,
        views: [
          KeepAliveWrapper(
            // 聊天项包含 SelectableText 与表情，切页销毁后会在返回时集中重建，
            // 造成可见的卡顿；保留列表和滚动状态，避免每次切回都从零挂载。
            child: Obx(
              () => _ChatScrollOnMount(
                room: room,
                child: Stack(
                  children: [
                    ListView.separated(
                      controller: room.scrollController,
                      separatorBuilder: (_, i) => Obx(
                        () => SizedBox(
                          // *2与原来的EdgeInsets.symmetric(vertical: )做兼容
                          height: AppSettingsController.instance.chatTextGap.value * 2,
                        ),
                      ),
                      padding: const EdgeInsets.fromLTRB(
                        12,
                        kFloatingTabBarOverlayHeight + 4,
                        12,
                        12,
                      ),
                      itemCount: room.messages.length,
                      // 到上限后头部会裁掉旧消息、所有下标整体前移。没有这个回调，
                      // 每个可见项都会因 key 对不上被销毁重建（入场动画状态、文字
                      // 选区都会丢）；返回消息的新下标后列表项才能跟着消息移动。
                      findItemIndexCallback: (key) {
                        if (key is! ValueKey<LiveMessage>) {
                          return null;
                        }
                        final index = room.messages.indexOf(key.value);
                        return index == -1 ? null : index;
                      },
                      itemBuilder: (context, i) {
                        var item = room.messages[i];
                        return _ChatMessageEntrance(
                          // 到达上限后每来一条都会移除头部一条；按对象身份建 key，
                          // 列表项才会跟着消息走，而不是原地换内容。
                          key: ValueKey(item),
                          room: room,
                          message: item,
                          child: buildMessageItem(item, context),
                        );
                      },
                    ),
                    if (room.disableAutoScroll.value)
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: _toolbarPillButton(
                          onPressed: () => room.resumeChatFollow(),
                          backgroundColor: context.colorScheme.secondaryContainer,
                          foregroundColor: context.colorScheme.onSecondaryContainer,
                          icon: AppIcons.expandMore,
                          label: "最新",
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          buildSuperChats(topPadding: kFloatingTabBarOverlayHeight + 4),
          buildFollowList(topPadding: kFloatingTabBarOverlayHeight),
          buildSettings(context, topPadding: kFloatingTabBarOverlayHeight + 4),
        ],
      ),
    );
  }

  Widget buildMessageItem(LiveMessage message, BuildContext context) {
    final scheme = context.colorScheme;
    if (message.userName == "LiveSysMessage") {
      return Obx(
        () => SelectionArea(
          child: Text(
            message.message,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: AppSettingsController.instance.chatTextSize.value,
            ),
          ),
        ),
      );
    }

    return _ChatMessageBubble(
      room: room,
      message: message,
      repeatCountSpans: _repeatCountSpans,
      contextMenuBuilderFactory: _contextMenuBuilderFor,
    );
  }

  /// 合并计数的「×N」后缀：合并模式下重复弹幕只有一条展示项，计数写在这里。
  List<InlineSpan> _repeatCountSpans(LiveMessage message) {
    if (message.repeatCount <= 1) {
      return const [];
    }
    return [
      TextSpan(
        text: " ×${message.repeatCount.humanizedCount(locale: 'zh_CN')}",
        style: TextStyle(
          color: AppPalette.orangeAccent,
          fontWeight: FontWeight.bold,
          fontSize: AppSettingsController.instance.chatTextSize.value * 0.9,
        ),
      ),
    ];
  }

  /// 会渲染出表情的消息，只在**选区里没有真实文字**时不建上下文菜单。
  ///
  /// `Text.rich` 里的 `WidgetSpan` 在选区文本里是一个占位字符（`\uFFFC`）。
  /// 仅选中表情图片时剥掉占位符与空白后为空，此时不弹无效的「复制」菜单；
  /// 混排消息（`白花300块[热]`）选中正文时仍保留复制与翻译能力。
  Widget Function(BuildContext, SelectableRegionState) _contextMenuBuilderFor(
    LiveMessage message, {
    required String Function() selectedTextProvider,
    ChatTranslationEntry? entry,
    ChatTranslateDisplayMode displayMode = ChatTranslateDisplayMode.bilingual,
  }) {
    final rendersEmoticon = message.emoticons?.isNotEmpty ?? false;
    final canTranslate = extractTranslatableText(message).isNotEmpty;
    return (context, state) {
      final selectedText = selectedTextProvider();
      if (rendersEmoticon && selectedText.isNotEmpty && stripEmoticonPlaceholder(selectedText).isEmpty) {
        return const SizedBox.shrink();
      }
      final buttonItems = List<ContextMenuButtonItem>.from(state.contextMenuButtonItems);
      if (canTranslate) {
        final actions = <String, VoidCallback>{};
        if (entry?.status == ChatTranslationStatus.translated) {
          actions['重新翻译'] = () => room.translateChatMessage(message);
          actions['隐藏译文'] = () => room.hideChatTranslation(message);
          if (displayMode == ChatTranslateDisplayMode.translationOnly) {
            actions['切换双语对照'] = () => AppSettingsController.instance.setChatTranslateDisplayMode(
                  ChatTranslateDisplayMode.bilingual.storageValue,
                );
          }
        } else {
          actions['翻译'] = () => room.translateChatMessage(message);
        }
        for (final action in actions.entries) {
          buttonItems.add(
            ContextMenuButtonItem(
              label: action.key,
              onPressed: () {
                action.value();
                state.hideToolbar();
                state.clearSelection();
              },
            ),
          );
        }
      }
      return TextSelectionMenu(
        owner: state.context,
        anchors: state.contextMenuAnchors,
        buttonItems: buttonItems,
      );
    };
  }

  Widget buildSuperChats({double topPadding = 12}) {
    return KeepAliveWrapper(
      child: Obx(
        () => ListView.separated(
          padding: EdgeInsets.fromLTRB(12, topPadding, 12, 12),
          itemCount: room.superChats.length,
          separatorBuilder: (_, i) => AppStyle.vGap12,
          itemBuilder: (_, i) {
            var item = room.superChats[i];
            return PrismGlassArrival(
              key: ValueKey('sc-${identityHashCode(item)}'),
              transitionToken: 1,
              highlight: true,
              maxBlurSigma: 5.0,
              child: SuperChatCard(item),
            );
          },
        ),
      ),
    );
  }

  /// 「设置」页签。
  ///
  /// 屏蔽项跟着聊天区走聚焦格（[room]），因为聊天显示的就是那一路的消息；
  /// 弹幕设置与画面尺寸（含自定义比例）也按格生效，同样走 [room]——多开时
  /// 只改聚焦格，不能悄悄落到页面主格上。定时关闭是窗口级，仍走 [controller]。
  Widget buildSettings(BuildContext context, {double topPadding = 12}) {
    final scheme = context.colorScheme;
    return ListView(
      padding: EdgeInsets.fromLTRB(12, topPadding, 12, 16),
      children: [
        Obx(
          () => Visibility(
            visible: controller.autoExitEnable.value,
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: AppRadius.md,
              ),
              child: Row(
                children: [
                  Icon(
                    AppIcons.timer,
                    size: 18,
                    color: scheme.onSecondaryContainer,
                  ),
                  AppStyle.hGap8,
                  Expanded(
                    child: Text(
                      "${parseDuration(controller.countdown.value)}后自动关闭",
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSecondaryContainer,
                        fontFeatures: kTabularFigures,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        // 多开参数旋钮。原来整段被「仅桌面」的平台门挡着（当时移动端根本没有多开），
        // 移动端适配后放开：里面几个旋钮（默认路数、压低开关与比例、各格弹幕、
        // 每路缓存）都是纯设置项，没有一个是窗口/平台相关的。
        // 多开现在是「动作」而不是模式（从关注面板加路），底栏不再有总开关；
        // 没在多开时整段不渲染（也不加解释性提示）。每个旋钮各自包 Obx —— 它们的
        // 取值要能随点击当场刷新，只订阅 enabled 是不够的。
        Obx(() {
          if (!controller.multiPlay.enabled.value) {
            return const SizedBox.shrink();
          }
          return Column(
            // 默认 center 会把分组标题缩成文字宽再居中，与「聊天区」「更多设置」
            // 的左对齐对不上；stretch 后标题占满整行、文字从左边起排。
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SettingsSectionHeader("多开播放", topPadding: 4),
              SettingsCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Obx(
                      () => SettingsSwitch(
                        title: "非聚焦自动压低",
                        value: AppSettingsController.instance.multiPlayDuckEnabled.value,
                        onChanged: (e) {
                          AppSettingsController.instance.setMultiPlayDuckEnabled(e);
                          // 设置只落盘，正在跑的几路要重下一次音量
                          controller.multiPlay.applyVolumes();
                        },
                      ),
                    ),
                    // 比例那行只在压低开着时出现：`SettingsNumber` 没有 disabled 态，
                    // 关着还摆在那儿是「可编辑但不生效」的假供应——按项目里
                    // 「空集合不显示」的规矩，直接不渲染比灰掉更诚实。
                    Obx(() {
                      if (!AppSettingsController.instance.multiPlayDuckEnabled.value) {
                        return const SizedBox.shrink();
                      }
                      return Column(
                        children: [
                          AppStyle.divider,
                          SettingsNumber(
                            title: "非聚焦音量",
                            value: (AppSettingsController.instance.multiPlayDuckVolume.value * 100).round(),
                            min: 0,
                            max: 100,
                            step: 5,
                            unit: "%",
                            onChanged: (e) {
                              AppSettingsController.instance.setMultiPlayDuckVolume(e / 100);
                              // 设置只落盘，正在跑的四路要重下一次音量
                              controller.multiPlay.applyVolumes();
                            },
                          ),
                        ],
                      );
                    }),
                    AppStyle.divider,
                    Obx(
                      () => SettingsNumber(
                        title: "默认路数",
                        value: AppSettingsController.instance.multiPlayDefaultTiles.value,
                        min: kMultiPlayMinTiles,
                        max: kMultiPlayMaxTiles,
                        step: 1,
                        unit: "路",
                        onChanged: (e) => AppSettingsController.instance.setMultiPlayDefaultTiles(e),
                      ),
                    ),
                    AppStyle.divider,
                    Obx(
                      () => SettingsSwitch(
                        title: "各格显示弹幕",
                        value: AppSettingsController.instance.multiPlayTileDanmaku.value,
                        onChanged: controller.multiPlay.setTileDanmakuVisible,
                      ),
                    ),
                    AppStyle.divider,
                    Obx(
                      () => SettingsNumber(
                        title: "每路缓存",
                        value: AppSettingsController.instance.multiPlayTileBufferSize.value,
                        min: 8,
                        max: 32,
                        step: 4,
                        unit: "MiB",
                        onChanged: AppSettingsController.instance.setMultiPlayTileBufferSize,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        }),
        const SettingsSectionHeader("播放", topPadding: 8),
        SettingsCard(
          child: Obx(
            () => SettingsSwitch(
              title: "音量均衡",
              value: AppSettingsController.instance.volumeNormalize.value,
              onChanged: AppSettingsController.instance.setVolumeNormalize,
            ),
          ),
        ),
        const SettingsSectionHeader("聊天区"),
        SettingsCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Obx(
                () => SettingsNumber(
                  title: "文字大小",
                  value: AppSettingsController.instance.chatTextSize.value.toInt(),
                  min: 8,
                  max: 36,
                  onChanged: (e) {
                    AppSettingsController.instance.setChatTextSize(
                      e.toDouble(),
                    );
                  },
                ),
              ),
              AppStyle.divider,
              Obx(
                () => SettingsNumber(
                  title: "上下间隔",
                  value: AppSettingsController.instance.chatTextGap.value.toInt(),
                  min: 0,
                  max: 12,
                  onChanged: (e) {
                    AppSettingsController.instance.setChatTextGap(e.toDouble());
                  },
                ),
              ),
            ],
          ),
        ),
        const SettingsSectionHeader("聊天区翻译"),
        SettingsCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Obx(() {
                final active = room.isChatAutoTranslateActive;
                final backoff = Get.isRegistered<ChatTranslationService>() &&
                    ChatTranslationService.instance.autoBackoffActive.value;
                final subtitle = active && backoff ? "聊天翻译限流冷却中，稍后自动恢复" : "使用哔哩哔哩 Index-Translate 免费接口";
                return SettingsSwitch(
                  title: "当前房间自动翻译",
                  subtitle: subtitle,
                  value: active,
                  onChanged: (_) => room.toggleChatAutoTranslate(),
                );
              }),
              AppStyle.divider,
              Obx(
                () => SettingsMenu<int>(
                  title: "译文展示",
                  value: AppSettingsController.instance.chatTranslateDisplayMode.value,
                  valueMap: ChatTranslateDisplayMode.menuMap,
                  onChanged: AppSettingsController.instance.setChatTranslateDisplayMode,
                ),
              ),
              AppStyle.divider,
              Obx(
                () => SettingsMenu<String>(
                  title: "目标语言",
                  value: AppSettingsController.instance.chatTranslateTargetLang.value,
                  valueMap: ChatTranslationLanguage.menuMap,
                  onChanged: AppSettingsController.instance.setChatTranslateTargetLang,
                ),
              ),
              AppStyle.divider,
              Obx(
                () => SettingsMenu<String>(
                  title: "翻译模型",
                  value: AppSettingsController.instance.chatTranslateModel.value,
                  valueMap: IndexTranslateModel.menuMap,
                  onChanged: AppSettingsController.instance.setChatTranslateModel,
                ),
              ),
            ],
          ),
        ),
        const SettingsSectionHeader("更多设置"),
        M3ESegmentedGroup(
          children: [
            SettingsAction(
              title: "关键词屏蔽",
              onTap: () => showFollowBlockShieldPanel(room, context: context),
            ),
            SettingsAction(
              title: "用户屏蔽",
              onTap: () => showFollowBlockShieldPanel(
                room,
                blockWords: false,
                context: context,
              ),
            ),
            SettingsAction(
              title: "弹幕设置",
              // 闭包而不是 tear-off：`room` 要在点按当下取，页签 build 之后
              // 切过焦点的话，tear-off 会把动作落回旧的那一格。
              onTap: () => showDanmakuSettings(
                room,
                perStreamerShield: true,
                context: context,
              ),
            ),
            SettingsAction(
              title: "定时关闭",
              onTap: () => showAutoExitPanel(controller, context: context),
            ),
            SettingsAction(
              title: "画面尺寸",
              onTap: () => showScaleModeInfo(room, context: context),
            ),
            SettingsAction(
              title: "自定义画面尺寸",
              onTap: () => showAspectRatioPanel(room, context: context),
            ),
          ],
        ),
      ],
    );
  }

  Widget buildFollowList({double topPadding = 0}) {
    return Obx(
      () {
        final service = FollowService.instance;
        final liveItems = service.liveList;
        return Stack(
          children: [
            PrismGlassRefreshPulse(
              pulseKey: service.updating.value ? 1 : 0,
              child: PrismRefreshView(
                padding: EdgeInsets.only(top: topPadding),
                onRefresh: service.refresh,
                child: ListView.builder(
                  itemCount: liveItems.length,
                  itemBuilder: (_, i) {
                    var item = liveItems[i];
                    return PrismGlassArrival(
                      key: ValueKey('live-follow-${item.id}'),
                      transitionToken: service.transitionTokenOf(item.id),
                      highlight: service.isTransitionedToLive(item.id),
                      child: Obx(() => _buildFollowRow(item)),
                    );
                  },
                ),
              ),
            ),
            // 开播状态还没到（冷启动直接进直播间时 onInit 触发的那一轮）：
            // 空列表不等于「没人播」，先给加载反馈，别让人以为关注丢了。
            if (service.updating.value && liveItems.isEmpty)
              const Positioned.fill(
                child: IgnorePointer(
                  child: AppLoaddingWidget(label: '正在刷新关注…'),
                ),
              ),
            if (Platform.isLinux || Platform.isWindows || Platform.isMacOS)
              Positioned(
                right: 12,
                bottom: 12,
                child: Obx(
                  () => DesktopRefreshButton(
                    refreshing: service.updating.value,
                    onPressed: service.refresh,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  /// 关注面板的一行：**点行＝看这一路，行尾那颗＝加入多开**。
  ///
  /// 这条拆分是「多开从模式改成动作」的核心：加入不再依赖一个全局模式开关
  /// （[MultiPlaySession.enabled] 现在由路数自动维护），而是行尾一颗 icon
  /// 直接表达的意图。
  ///
  /// 行点击的语义随之变干净了：**永远是「看这一路」**——
  /// 已在多开里就切焦点过去，不在就替换当前房间。原来行点击要靠 `enabled` 分流
  /// （[MultiPlaySession.onFollowItemTap]），模式一开，「点行」就变成了「加一路」，
  /// 想换台看都得先去关掉那一格。`onFollowItemTap` 保留给别处/旧入口。
  Widget _buildFollowRow(FollowUser item) {
    final site = Sites.allSites[item.siteId]!;
    final session = controller.multiPlay;
    // 多开时可能好几路同时在播，命中任意一格都算「在播」
    final playing = session.slots.any(
      (t) => t.site.id == item.siteId && t.roomId == item.roomId,
    );
    final slot = session.slotIndexOf(site, item.roomId);
    return FollowUserItem(
      item: item,
      playing: playing,
      onTap: () {
        if (slot >= 0) {
          // 已在多开里：切过去看它，别新建一路。
          session.focusSlot(slot);
          return;
        }
        // 「替换当前房间」在多开里也要落到聚焦格：这个页签与聊天/设置一样
        // 跟随聚焦格，替换主格会让面板切走的那一路不动、看不见的一路悄悄换台。
        room.confirmAndResetRoom(site, item.roomId);
      },
      trailing: _buildMultiPlayAddAction(site, item, slot),
    );
  }

  /// 行尾「加入多开」按钮；已在多开中的房间返回 null。
  /// 使用默认 `IconButton` 尺寸（24），与同列的在播指示及取消关注图标保持一致。
  Widget? _buildMultiPlayAddAction(Site site, FollowUser item, int slot) {
    if (!shouldShowMultiPlayAddAction(slot)) {
      return null;
    }
    return IconButton(
      tooltip: "加入多开播放",
      onPressed: () => controller.multiPlay.addRoomFromList(site, item.roomId),
      icon: const Icon(AppIcons.playlistAdd),
    );
  }

  /// AppBar 右上角。原先那颗「更多」的清单已并入 OSD 的 `⋮`（见
  /// `player_controls.dart` 里窗口化宿主的 `menuItems`），这里只剩聊天面板开关：
  /// 标题栏是这个面板唯一的常驻入口——OSD 会随播放自动隐藏，收起来以后就再也
  /// 找不到地方把它叫回来。
  ///
  /// 横竖屏均展示，保持与左上角返回键的视觉平衡：横屏控制右侧侧栏（左右双箭头），
  /// 竖屏控制视频下方聊天面板（上下双箭头）。
  List<Widget> buildAppbarActions({required Orientation orientation}) {
    final isLandscape = orientation == Orientation.landscape;
    return [
      Obx(() {
        final visible = controller.sidebarVisible.value;
        final tooltip = isLandscape ? (visible ? "收起右侧聊天面板" : "展开右侧聊天面板") : (visible ? "收起聊天面板" : "展开聊天面板");
        final icon = isLandscape
            ? (visible ? AppIcons.doubleArrowRight : AppIcons.doubleArrowLeft)
            : (visible ? AppIcons.doubleArrowDown : AppIcons.doubleArrowUp);
        return PrismBarIconButton(
          key: const ValueKey("live-room-chat-toggle"),
          tooltip: tooltip,
          onPressed: controller.toggleSidebar,
          icon: PrismGlassSwapIcon(
            child: Icon(
              icon,
              key: ValueKey((isLandscape, visible)),
              size: 20,
            ),
          ),
        );
      }),
    ];
  }

  String parseDuration(int sec) {
    // 转为时分秒
    var h = sec ~/ 3600;
    var m = (sec % 3600) ~/ 60;
    var s = sec % 60;
    if (h > 0) {
      return "${h.toString().padLeft(2, '0')}小时${m.toString().padLeft(2, '0')}分钟${s.toString().padLeft(2, '0')}秒";
    }
    if (m > 0) {
      return "${m.toString().padLeft(2, '0')}分钟${s.toString().padLeft(2, '0')}秒";
    }
    return "${s.toString().padLeft(2, '0')}秒";
  }
}

/// 视频区与聊天侧栏之间的拖动分隔条。
///
/// 拖动位移在本地累计（而不是每次读页面上的最新宽度）：页面重建总有一帧延迟，
/// 连续拖动时若拿旧宽度重算，中间的增量会被吞掉。
class _SidebarResizeHandle extends StatefulWidget {
  const _SidebarResizeHandle({
    required this.width,
    required this.onWidthChanged,
    required this.onWidthChangeEnd,
  });

  /// 本轮拖动开始时的侧栏宽度。
  final double width;

  final ValueChanged<double> onWidthChanged;
  final VoidCallback onWidthChangeEnd;

  @override
  State<_SidebarResizeHandle> createState() => _SidebarResizeHandleState();
}

class _SidebarResizeHandleState extends State<_SidebarResizeHandle> {
  double? _startWidth;
  double _dragDx = 0;
  bool _hovering = false;

  void _startDrag(DragStartDetails _) {
    setState(() {
      _startWidth = widget.width;
      _dragDx = 0;
    });
  }

  void _updateDrag(DragUpdateDetails details) {
    final start = _startWidth;
    if (start == null) {
      return;
    }
    _dragDx += details.delta.dx;
    // 分隔条往左拖 → 侧栏变宽，所以是减。
    widget.onWidthChanged(start - _dragDx);
  }

  void _endDrag() {
    if (_startWidth == null) {
      return;
    }
    setState(() {
      _startWidth = null;
      _dragDx = 0;
    });
    widget.onWidthChangeEnd();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final active = _hovering || _startWidth != null;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeLeftRight,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: _startDrag,
        onHorizontalDragUpdate: _updateDrag,
        onHorizontalDragEnd: (_) => _endDrag(),
        onHorizontalDragCancel: _endDrag,
        child: SizedBox(
          width: kLiveRoomSidebarHandleWidth,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
                width: active ? 2 : 1,
                color: active ? scheme.primary.withValues(alpha: 0.45) : scheme.outlineVariant.withValues(alpha: 0.45),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
                width: active ? 4 : 0,
                height: active ? 36 : 0,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: AppRadius.full,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 可沿横向或纵向收起的面板。
///
/// 收起只动主轴尺寸、内容保持展开时的排版（`OverflowBox` 固定按目标尺寸布局再
/// `ClipRect` 裁掉），所以动画途中内容不会跟着变窄/变矮重排。
///
/// 尺寸由动画自己插值，不用 `AnimatedContainer`：拖分隔条时 [extent] 每帧都在变，
/// 隐式动画会去追一个一直在跑的目标，手感会发黏。
class CollapsiblePanel extends StatefulWidget {
  const CollapsiblePanel({
    super.key,
    required this.axis,
    required this.visible,
    required this.extent,
    required this.child,
  });

  final Axis axis;
  final bool visible;
  final double extent;
  final Widget child;

  @override
  State<CollapsiblePanel> createState() => _CollapsiblePanelState();
}

class _CollapsiblePanelState extends State<CollapsiblePanel> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: widget.visible ? 1 : 0,
  );
  late final Animation<double> _progress = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );

  @override
  void didUpdateWidget(covariant CollapsiblePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible != oldWidget.visible) {
      widget.visible ? _controller.forward() : _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isHorizontal = widget.axis == Axis.horizontal;
    return AnimatedBuilder(
      animation: _progress,
      child: widget.child,
      builder: (context, child) {
        final currentExtent = widget.extent * _progress.value;
        // 尺寸到 0 也不摘掉 child：聊天列表的状态（滚动位置、局部 State）应该在
        // 再展开时还在，而这里一换 `SizedBox.shrink` 就会把整棵子树卸载。
        //
        // 但只裁剪是不够的：`ClipRect` 不管语义、焦点与 Ticker，收起后 Tab 仍能
        // 走到看不见的聊天控件、读屏仍会念整片聊天、加载动画也还在出帧。收起期间
        // 一并停掉这四条通路（与 `widgets/ticker_offstage.dart` 同一思路），展开
        // 时立刻恢复。
        return SizedBox(
          width: isHorizontal ? currentExtent : double.infinity,
          height: isHorizontal ? null : currentExtent,
          child: ClipRect(
            child: OverflowBox(
              // 横向贴左：面板收起时内容跟着交界线往右滑出；
              // 纵向贴顶：面板收起时内容跟着交界线往下滑出。
              alignment: isHorizontal ? Alignment.centerLeft : Alignment.topCenter,
              minWidth: isHorizontal ? widget.extent : null,
              maxWidth: isHorizontal ? widget.extent : null,
              minHeight: isHorizontal ? null : widget.extent,
              maxHeight: isHorizontal ? null : widget.extent,
              child: TickerMode(
                enabled: widget.visible,
                child: ExcludeSemantics(
                  excluding: !widget.visible,
                  child: ExcludeFocus(
                    excluding: !widget.visible,
                    child: child!,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 可收起的右侧聊天面板（[CollapsiblePanel] 的横向封装）。
class CollapsibleSidebar extends StatelessWidget {
  const CollapsibleSidebar({
    super.key,
    required this.visible,
    required this.width,
    required this.child,
  });

  final bool visible;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CollapsiblePanel(
      axis: Axis.horizontal,
      visible: visible,
      extent: width,
      child: child,
    );
  }
}

/// 聊天区那一排 Tab（聊天 / SC / 关注 / 设置）。
///
/// 换成自己持有 [TabController] 而不是 `DefaultTabController`，是为了让**页外**
/// 也能切页：快捷键 G 在非全屏下没有「换台」那块右侧面板（它只有右侧面板一种
/// 容器，窗口化下会盖住右栏），改成把这里切到「关注」Tab——同一个功能，
/// 用这个宿主本来就有的一种形态呈现。
///
/// 目标页码存在 [LiveRoomController.chatTab] 上，双向同步而不是单向命令：
/// - 用户手点 Tab → 写回 Rx；
/// - 快捷键写 Rx → 本组件 `animateTo`。
///
/// 之所以不登记「当前由哪个实例负责切页」：多开时移动端那个聊天抽屉与本侧栏
/// 是**两个**实例，登记式要处理挂载/卸载顺序（后开的关掉后得把指针还给前者），
/// 而共享一个页码让两边一起跟着走，既没有生命周期问题也更符合直觉。
class _ChatTabs extends StatefulWidget {
  const _ChatTabs({
    required this.page,
    required this.room,
    required this.views,
  });

  /// 页主格：Tab 页码挂它身上（与快捷键读的同一个对象）。
  final LiveRoomController page;

  /// 当前聚焦格：用于动态展示 SC 计数。
  final LiveRoomController room;

  final List<Widget> views;

  @override
  State<_ChatTabs> createState() => _ChatTabsState();
}

class _ChatTabsState extends State<_ChatTabs> with SingleTickerProviderStateMixin {
  late final prism_tab.TabController _controller;

  /// 观察共享页码的 worker。
  ///
  /// 用 `ever()` 而不是 `chatTab.addListener`：GetX 的 `Rx.addListener` 收的是
  /// `GetStream`（它自己的流对象），不是 Flutter 的 `VoidCallback`——Rx 不是
  /// `Listenable`，硬套会编译不过。`ever` 正是「值每次变化都回调」这个语义，
  /// 且返回的 Worker 必须在本组件 dispose 时收掉，否则抽屉反复开关会攒出
  /// 一串指向已销毁 State 的回调。
  Worker? _tabSync;

  @override
  void initState() {
    super.initState();
    _controller = prism_tab.TabController(
      length: widget.views.length,
      vsync: this,
      // 从共享页码起建：聊天抽屉每次打开都重建，不读它就只能回到「聊天」。
      initialIndex: widget.page.chatTab.value.clamp(0, widget.views.length - 1),
    );
    _controller.addListener(_onTabChanged);
    _tabSync = ever<int>(widget.page.chatTab, (_) => _onRequestedTab());
  }

  @override
  void didUpdateWidget(_ChatTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page != widget.page) {
      _tabSync?.dispose();
      _tabSync = ever<int>(widget.page.chatTab, (_) => _onRequestedTab());
      _onRequestedTab();
    }
  }

  @override
  void dispose() {
    _tabSync?.dispose();
    _controller
      ..removeListener(_onTabChanged)
      ..dispose();
    super.dispose();
  }

  /// 手点/滑动切页 → 写回共享页码。
  ///
  /// 不需要「是不是我们自己 animateTo 触发的」那种标志位：`_onRequestedTab` 只在
  /// 页码与本实例不同时才 animateTo，animateTo 之后本回调里的相等检查必然成立，
  /// 回写被这一个等式挡掉——单向传播已经闭环，加标志位只会多一处要对齐的状态。
  void _onTabChanged() {
    if (mounted) {
      setState(() {});
    }
    if (widget.page.chatTab.value != _controller.index) {
      widget.page.chatTab.value = _controller.index;
    }
  }

  /// 外部（快捷键）改了页码 → 切过去。
  void _onRequestedTab() {
    final target = widget.page.chatTab.value;
    if (!mounted || target == _controller.index) {
      return;
    }
    _controller.animateTo(target);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        RepaintBoundary(
          child: prism_tab.TabBarView(controller: _controller, children: widget.views),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: segmentedControlOverhangY,
            ),
            child: Obx(() {
              final scCount = widget.room.superChats.length;
              final scLabel = scCount > 0 ? "SC(${scCount.humanizedCount(locale: 'zh_CN')})" : "SC";
              return PrismFloatingTabBar<int>(
                controller: _controller,
                segments: [
                  (0, "聊天"),
                  (1, scLabel),
                  (2, "关注"),
                  (3, "设置"),
                ],
                value: _controller.index,
                onChanged: (next) {
                  if (next != _controller.index) {
                    AppHaptics.selection();
                    _controller.animateTo(next);
                  }
                },
              );
            }),
          ),
        ),
      ],
    );
  }
}

/// 聊天列表重新挂载时接回滚动位置。
///
/// 全屏（或竖屏/横屏切换、多开切聚焦格）会把聊天区整棵子树摘掉，新的
/// ScrollPosition 从 0 起；这里在首帧布局完成后让 controller 决定落到底
/// 还是回到离开前的位置。
class _ChatScrollOnMount extends StatefulWidget {
  const _ChatScrollOnMount({required this.room, required this.child});

  final LiveRoomController room;
  final Widget child;

  @override
  State<_ChatScrollOnMount> createState() => _ChatScrollOnMountState();
}

class _ChatScrollOnMountState extends State<_ChatScrollOnMount> {
  @override
  void initState() {
    super.initState();
    _scheduleRestore();
  }

  @override
  void didUpdateWidget(covariant _ChatScrollOnMount oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 多开切聚焦格时 State 不重建，但列表已经换绑到另一路的 ScrollController。
    if (widget.room != oldWidget.room) {
      _scheduleRestore();
    }
  }

  void _scheduleRestore() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.room.restoreChatScrollOnMount();
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 聊天消息的入场：新消息第一次上屏时做一次很短的淡入 + 上移。
///
/// 只动透明度和绘制偏移、不动布局高度：列表从第一条起就是最终尺寸，滚底
/// 动画拿到的 maxScrollExtent 不会在动画期间反复变化。
class _ChatMessageEntrance extends StatefulWidget {
  const _ChatMessageEntrance({
    super.key,
    required this.room,
    required this.message,
    required this.child,
  });

  final LiveRoomController room;
  final LiveMessage message;
  final Widget child;

  @override
  State<_ChatMessageEntrance> createState() => _ChatMessageEntranceState();
}

class _ChatMessageEntranceState extends State<_ChatMessageEntrance> with SingleTickerProviderStateMixin {
  static const Duration _kDuration = Duration(milliseconds: 240);
  static const double _kMaxBlurSigma = 4.5;

  AnimationController? _controller;
  Animation<double>? _opacity;
  Animation<Offset>? _offset;
  Animation<double>? _scale;
  bool _hasBlurSlot = false;
  bool _claimed = false;

  @override
  void initState() {
    super.initState();
    // 只在元素第一次挂载时决定，之后外层因新消息重建多少次都不变：若在
    // build 里判断，动画跑一半就会被换回静态内容、直接闪到终态。
    _claimed = widget.room.claimChatMessageEntrance(widget.message);
    if (!_claimed) {
      return;
    }
    final controller = AnimationController(vsync: this, duration: _kDuration)
      ..addStatusListener(_handleStatus)
      ..forward();
    _controller = controller;
    _opacity = controller.drive(CurveTween(curve: Curves.easeOutCubic));
    _offset = controller.drive(
      Tween<Offset>(
        begin: const Offset(0, .18),
        end: Offset.zero,
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
    );
    _scale = controller.drive(
      Tween<double>(
        begin: 0.96,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_claimed || _controller == null) {
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _releaseBlurSlot();
      _controller!.value = 1.0;
      return;
    }
    if (!_hasBlurSlot && _controller!.isAnimating && LiquidGlassScope.of(context)) {
      _hasBlurSlot = PrismBlurBudget.tryAcquire();
    }
  }

  void _handleStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed || status == AnimationStatus.dismissed) {
      _releaseBlurSlot();
    }
  }

  void _releaseBlurSlot() {
    if (_hasBlurSlot) {
      _hasBlurSlot = false;
      PrismBlurBudget.release();
    }
  }

  @override
  void dispose() {
    _releaseBlurSlot();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final opacity = _opacity;
    final offset = _offset;
    final scale = _scale;
    if (controller == null || opacity == null || offset == null || scale == null) {
      return widget.child;
    }
    final glass = LiquidGlassScope.of(context);
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final t = clampDouble(opacity.value, 0.0, 1.0);
        if (t >= 0.999 && !controller.isAnimating) {
          return child!;
        }
        final sigma = (glass && _hasBlurSlot) ? _kMaxBlurSigma * (1.0 - t) : 0.0;
        Widget core = child!;
        if (sigma > 0.05) {
          core = ImageFiltered(
            enabled: true,
            imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: core,
          );
        }
        return FadeTransition(
          opacity: opacity,
          child: SlideTransition(
            position: offset,
            child: ScaleTransition(
              scale: scale,
              alignment: Alignment.centerLeft,
              child: core,
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// 聊天气泡：使用 `SelectionArea` 包裹 `Text.rich` 以按内容自适应宽度。
/// （`prism_ui` 的 `SelectableText` 基于 `TextField`，默认 `forceLine: true` 会把所有气泡撑满整行。）
///
/// 桌面端悬停气泡行时，右侧轻量显现翻译快捷图标，无需先选中文字再右键。
class _ChatMessageBubble extends StatefulWidget {
  const _ChatMessageBubble({
    required this.room,
    required this.message,
    required this.repeatCountSpans,
    required this.contextMenuBuilderFactory,
  });

  final LiveRoomController room;
  final LiveMessage message;
  final List<InlineSpan> Function(LiveMessage) repeatCountSpans;
  final Widget Function(BuildContext, SelectableRegionState) Function(
    LiveMessage message, {
    required String Function() selectedTextProvider,
    ChatTranslationEntry? entry,
    ChatTranslateDisplayMode displayMode,
  }) contextMenuBuilderFactory;

  @override
  State<_ChatMessageBubble> createState() => _ChatMessageBubbleState();
}

class _ChatMessageBubbleState extends State<_ChatMessageBubble> {
  bool _hovering = false;
  String _selectedText = '';

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final message = widget.message;
    final room = widget.room;
    final canTranslate = extractTranslatableText(message).isNotEmpty;

    return MouseRegion(
      onEnter: (_) {
        if (!_hovering) setState(() => _hovering = true);
      },
      onExit: (_) {
        if (_hovering) setState(() => _hovering = false);
      },
      child: Obx(() {
        final settings = AppSettingsController.instance;
        final fontSize = settings.chatTextSize.value;
        final entry = room.chatTranslator.entryOf(message).value;
        final displayMode = ChatTranslateDisplayMode.fromStorage(settings.chatTranslateDisplayMode.value);
        final menuBuilder = widget.contextMenuBuilderFactory(
          message,
          selectedTextProvider: () => _selectedText,
          entry: entry,
          displayMode: displayMode,
        );

        final translatedText = entry?.status == ChatTranslationStatus.translated ? entry?.translatedText?.trim() : null;
        final isTranslated = translatedText != null && translatedText.isNotEmpty;
        final isManualLoading = entry?.status == ChatTranslationStatus.translating && (entry?.manual == true);
        final isManualFailed = entry?.status == ChatTranslationStatus.failed && (entry?.manual == true);

        Widget buildOriginalText() => Text.rich(
              TextSpan(
                text: "${message.userName}：",
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                  fontSize: fontSize,
                ),
                children: [
                  ...buildChatMessageSpans(
                    context,
                    message,
                    TextStyle(
                      color: scheme.onSurface,
                      fontSize: fontSize,
                    ),
                  ),
                  ...widget.repeatCountSpans(message),
                ],
              ),
            );

        final Widget content;
        if (isTranslated && displayMode == ChatTranslateDisplayMode.translationOnly) {
          content = Text.rich(
            TextSpan(
              text: "${message.userName}：",
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
                fontSize: fontSize,
              ),
              children: [
                TextSpan(
                  text: translatedText,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: fontSize,
                  ),
                ),
                ...widget.repeatCountSpans(message),
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Icon(
                      Remix.translate_2,
                      size: (fontSize * 0.85).clamp(11.0, 16.0),
                      color: scheme.primary.withValues(alpha: 0.75),
                    ),
                  ),
                ),
              ],
            ),
          );
        } else if (isTranslated) {
          content = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              buildOriginalText(),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: IntrinsicHeight(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(1),
                        ),
                        child: const SizedBox(width: 2),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          translatedText,
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: (fontSize * 0.92).clamp(10.0, 34.0),
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        } else if (isManualLoading) {
          content = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              buildOriginalText(),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  "翻译中…",
                  style: TextStyle(
                    fontSize: (fontSize * 0.85).clamp(10.0, 28.0),
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          );
        } else if (isManualFailed) {
          content = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              buildOriginalText(),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => room.translateChatMessage(message),
                  child: Text(
                    "翻译失败，点此重试",
                    style: TextStyle(
                      fontSize: (fontSize * 0.85).clamp(10.0, 28.0),
                      color: scheme.error,
                    ),
                  ),
                ),
              ),
            ],
          );
        } else {
          content = buildOriginalText();
        }

        return Row(
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: Container(
                decoration: BoxDecoration(
                  color:
                      scheme.brightness == Brightness.dark ? scheme.surfaceContainerHigh : scheme.surfaceContainerLow,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(AppCorner.xs),
                    topRight: Radius.circular(AppCorner.md),
                    bottomLeft: Radius.circular(AppCorner.md),
                    bottomRight: Radius.circular(AppCorner.md),
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: SelectionArea(
                  onSelectionChanged: (selected) => _selectedText = selected?.plainText ?? '',
                  contextMenuBuilder: menuBuilder,
                  child: content,
                ),
              ),
            ),
            if (_hovering && canTranslate)
              Padding(
                padding: const EdgeInsets.only(left: 2),
                child: IconButton(
                  tooltip: isTranslated ? "隐藏译文" : "翻译",
                  onPressed: () {
                    if (isTranslated) {
                      room.hideChatTranslation(message);
                    } else {
                      room.translateChatMessage(message);
                    }
                  },
                  icon: Icon(
                    Remix.translate_2,
                    size: 15,
                    color: isTranslated ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        );
      }),
    );
  }
}
