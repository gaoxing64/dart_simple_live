import 'package:simple_live_app/modules/live_room/multi_play/multi_play_session.dart';

import 'dart:async';
import 'dart:io';

import 'package:floating/floating.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:lottie/lottie.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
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
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/context_menu.dart';
import 'package:simple_live_app/widgets/desktop_refresh_button.dart';
import 'package:simple_live_app/widgets/follow_user_item.dart';
import 'package:simple_live_app/widgets/keep_alive_wrapper.dart';
import 'package:simple_live_app/widgets/m3e_loading_indicator.dart';
import 'package:simple_live_app/widgets/net_image.dart';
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
        final scheme = Theme.of(context).colorScheme;
        return Scaffold(
          appBar: AppBar(title: const Text("直播间加载失败")),
          body: Center(
            child: Padding(
              padding: AppStyle.edgeInsetsA20,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Container(
                  padding: AppStyle.edgeInsetsA24,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: M3EShape.radiusExtraLarge,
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
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      AppStyle.vGap4,
                      Text(
                        controller.error?.toString() ?? "未知错误",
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
                          FilledButton.tonalIcon(
                            onPressed: controller.copyErrorDetail,
                            icon: const Icon(Remix.file_copy_line, size: 18),
                            label: const Text(
                              "复制信息",
                              maxLines: 1,
                              softWrap: false,
                            ),
                          ),
                          FilledButton.icon(
                            onPressed: controller.refreshRoom,
                            icon: const Icon(Remix.refresh_line, size: 18),
                            label: const Text(
                              "刷新",
                              maxLines: 1,
                              softWrap: false,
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
            if (SmartDialog.checkExist(
              dialogTypes: const {SmartAllDialogType.custom},
            )) {
              unawaited(Utils.hideRightDialogAsync());
              return;
            }
            controller.exitFull();
          },
          child: Scaffold(body: buildLiveRoomVideoArea()),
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
          return Scaffold(
            appBar: AppBar(
              title: Obx(() => Text(room.detail.value?.title ?? "直播间")),
              actions: buildAppbarActions(
                // 竖屏没有右侧面板，收起/展开无从谈起；横屏才给这颗开关。
                showChatToggle: orientation == Orientation.landscape,
              ),
            ),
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
            if (SmartDialog.checkExist(
              dialogTypes: const {SmartAllDialogType.custom},
            )) {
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
    return Obx(() {
      final active = multiPlay.isActive;
      final size = MediaQuery.sizeOf(context);
      // 单画面：16/9 条带。多开：按格数定高，夹不出来（屏太矮）时退回 16/9 ——
      // 此时网格会被引擎折成 1 格，比硬排几格各自低于下限要好。
      final videoHeight = !active
          ? null
          : (resolvePortraitVideoHeight(
                screenW: size.width,
                screenH: size.height,
                rows: multiPlay.slots.length,
              ) ??
              size.width * 9 / 16);

      final video = videoHeight == null
          ? AspectRatio(aspectRatio: 16 / 9, child: buildLiveRoomVideoArea())
          : SizedBox(height: videoHeight, child: buildLiveRoomVideoArea());
      final double videoAreaHeight = videoHeight ?? size.width * 9 / 16;

      return Stack(
        fit: StackFit.expand,
        children: [
          Column(
            children: [
              video,
              // 侧栏与竖屏共用同一列（`Expanded` 给它有界高度——`buildMessageArea`
              // 内部是Expanded，套进无界高度会直接抛错）。
              Expanded(child: buildChatColumn(context)),
              buildBottomActions(context),
            ],
          ),
          // 窄屏竖屏非全屏时 OSD 不放在视频区里：通栏表单一进 16:9 条带就会
          // 把整块画面盖住。下移到视频下沿，只盖聊天区；全屏/宽屏仍走视频内浮层。
          // 多开保持原样（格子没有完整播放控件，页面也不替它出 OSD）。
          if (!active)
            Positioned.fill(
              top: videoAreaHeight,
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
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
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
          TextButton.icon(
            style: TextButton.styleFrom(textStyle: _toolbarTextStyle),
            onPressed: () => room.refreshRoom(),
            icon: const Icon(Remix.refresh_line),
            label: const Text("刷新", maxLines: 1, softWrap: false),
          ),
          AppStyle.hGap8,
          Obx(
            () => room.followed.value
                ? FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      textStyle: _toolbarTextStyle,
                      backgroundColor: scheme.surfaceContainerHighest,
                      foregroundColor: scheme.onSurface,
                    ),
                    onPressed: () {
                      M3EHaptics.light();
                      room.removeFollowUser();
                    },
                    icon: Icon(Remix.heart_fill, color: scheme.primary),
                    label: const Text("取消关注", maxLines: 1, softWrap: false),
                  )
                : FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(textStyle: _toolbarTextStyle),
                    onPressed: () {
                      M3EHaptics.light();
                      room.followUser();
                    },
                    icon: const Icon(Remix.heart_line),
                    label: const Text("关注", maxLines: 1, softWrap: false),
                  ),
          ),
          const Expanded(child: Center()),
          ..._buildTabletRightActions(),
        ],
      ),
    );
  }

  /// 底栏右侧的两个动作：分享 + 浏览器打开/复制链接。
  List<Widget> _buildTabletRightActions() {
    return [
      TextButton.icon(
        style: TextButton.styleFrom(textStyle: _toolbarTextStyle),
        onPressed: () => room.share(),
        icon: const Icon(Remix.share_line),
        label: const Text("分享", maxLines: 1, softWrap: false),
      ),
      (Platform.isWindows || Platform.isLinux)
          ? TextButton.icon(
              style: TextButton.styleFrom(textStyle: _toolbarTextStyle),
              onPressed: () => room.visitWebLive(),
              icon: const Icon(Remix.chrome_fill),
              label: const Text("浏览器打开", maxLines: 1, softWrap: false),
            )
          : TextButton.icon(
              style: TextButton.styleFrom(textStyle: _toolbarTextStyle),
              onPressed: () => room.copyUrl(),
              icon: const Icon(Remix.file_copy_line),
              label: const Text("复制链接", maxLines: 1, softWrap: false),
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
    final scheme = Theme.of(context).colorScheme;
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
                style: TextStyle(fontSize: 16, color: Colors.white),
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
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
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
              child: Stack(
                children: [
                  Container(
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
                  Positioned.fill(
                    child: Material(
                      type: MaterialType.transparency,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: const ValueKey("live-room-anchor-avatar"),
                        customBorder: const CircleBorder(),
                        onTap: room.showAnchorDetail,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ],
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
                borderRadius: M3EShape.radiusFull,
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
    final scheme = Theme.of(context).colorScheme;
    final followBaseStyle = FilledButton.styleFrom(
      textStyle: _toolbarTextStyle,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      minimumSize: const Size(0, 40),
    );
    final actionButtonStyle = TextButton.styleFrom(
      textStyle: _toolbarTextStyle,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      minimumSize: const Size(0, 40),
    );
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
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
                  ? FilledButton.tonalIcon(
                      style: followBaseStyle.copyWith(
                        backgroundColor: WidgetStatePropertyAll(
                          scheme.surfaceContainerHighest,
                        ),
                        foregroundColor: WidgetStatePropertyAll(
                          scheme.onSurface,
                        ),
                      ),
                      onPressed: () {
                        M3EHaptics.light();
                        room.removeFollowUser();
                      },
                      icon: Icon(
                        Remix.heart_fill,
                        size: 18,
                        color: scheme.primary,
                      ),
                      label: _buildSingleLineButtonLabel("取消关注"),
                    )
                  : FilledButton.tonalIcon(
                      style: followBaseStyle,
                      onPressed: () {
                        M3EHaptics.light();
                        room.followUser();
                      },
                      icon: const Icon(Remix.heart_line, size: 18),
                      label: _buildSingleLineButtonLabel("关注"),
                    ),
            ),
          ),
          AppStyle.hGap8,
          Expanded(
            flex: 3,
            child: TextButton.icon(
              style: actionButtonStyle,
              onPressed: () => room.refreshRoom(),
              icon: const Icon(Remix.refresh_line, size: 18),
              label: _buildSingleLineButtonLabel("刷新"),
            ),
          ),
          Expanded(
            flex: 3,
            child: TextButton.icon(
              style: actionButtonStyle,
              onPressed: () => room.share(),
              icon: const Icon(Remix.share_line, size: 18),
              label: _buildSingleLineButtonLabel("分享"),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildMessageArea(BuildContext context) {
    return Expanded(
      // 原先这里是 DefaultTabController：够用，但外部**切不动页**。快捷键 G 在
      // 非全屏下要做的正是「跳到关注」，而 Default 作用域只读不写，所以改成
      // 自己持有 TabController，TabBar / TabBarView 显式传 controller。
      // `page` 传本页主格（不是聚焦格）：切页入口登记在它身上，与快捷键
      // 读的 `PlayerShortcuts.controller` 是同一个对象；四个 Tab 的**内容**
      // 照旧跟着 `room`（聚焦格）走。
      child: _ChatTabs(
        page: controller,
        tabs: [
          const Tab(height: 34, text: "聊天"),
          Tab(
            height: 34,
            child: Obx(
              () => FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  room.superChats.isNotEmpty ? "SC(${room.superChats.length.humanizedCount(locale: 'zh_CN')})" : "SC",
                  maxLines: 1,
                  softWrap: false,
                ),
              ),
            ),
          ),
          const Tab(height: 34, text: "关注"),
          const Tab(height: 34, text: "设置"),
        ],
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
                      padding: AppStyle.edgeInsetsA12.copyWith(bottom: 56),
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
                    Positioned(
                      right: 12,
                      bottom: 12,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (room.disableAutoScroll.value) ...[
                            FilledButton.tonalIcon(
                              onPressed: () => room.resumeChatFollow(),
                              icon: const Icon(Icons.expand_more_rounded, size: 18),
                              label: const Text("最新", maxLines: 1, softWrap: false),
                            ),
                            AppStyle.vGap8,
                          ],
                          _ChatTranslateQuickButton(room: room),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          buildSuperChats(),
          buildFollowList(),
          buildSettings(context),
        ],
      ),
    );
  }

  Widget buildMessageItem(LiveMessage message, BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (message.userName == "LiveSysMessage") {
      return Obx(
        () => SelectableText(
          message.message,
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: AppSettingsController.instance.chatTextSize.value,
          ),
        ),
      );
    }

    return _ChatMessageBubble(
      room: room,
      message: message,
      repeatCountSpans: _repeatCountSpans,
      contextMenuBuilderFactory: _contextMenuBuilderFor,
      defaultContextMenu: _defaultContextMenu,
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
          color: Colors.orangeAccent,
          fontWeight: FontWeight.bold,
          fontSize: AppSettingsController.instance.chatTextSize.value * 0.9,
        ),
      ),
    ];
  }

  /// 会渲染出表情的消息，只在**选区里没有真实文字**时不建上下文菜单。
  ///
  /// `SelectableText.rich` 里的 `WidgetSpan` 在文本里是一个占位字符（`\uFFFC`）。
  /// 右键落在图片上时会把这个占位符当成一个"词"选中：selection 是**有效的**，
  /// 但 `customContextMenuBuilder` 拿它去 `textInside` 时又可能越界抛
  /// `RangeError (start)`；系统默认菜单则干脆给出「复制」，复制出来的是一个
  /// 看不见的占位符——两者都不是可用状态。
  /// 判据因此不能只看 `selection.isValid`，要看剥掉占位符与空白之后还剩不剩
  /// 真实文字：混排消息（`白花300块[热]`）右键点在正文上仍应保留复制能力。
  Widget Function(BuildContext, EditableTextState) _contextMenuBuilderFor(
    LiveMessage message, {
    required Widget Function(BuildContext, EditableTextState) fallback,
    ChatTranslationEntry? entry,
    ChatTranslateDisplayMode displayMode = ChatTranslateDisplayMode.bilingual,
  }) {
    final rendersEmoticon = message.emoticons?.isNotEmpty ?? false;
    final canTranslate = extractTranslatableText(message).isNotEmpty;
    return (context, state) {
      final value = state.textEditingValue;
      if (rendersEmoticon && !shouldShowContextMenu(value.text, value.selection)) {
        return _noContextMenu(context, state);
      }
      if (!canTranslate ||
          !value.selection.isValid ||
          value.selection.start < 0 ||
          value.selection.end > value.text.length) {
        return fallback(context, state);
      }
      final actions = <String, void Function(String)?>{};
      if (entry?.status == ChatTranslationStatus.translated) {
        actions['重新翻译'] = (_) => room.translateChatMessage(message);
        actions['隐藏译文'] = (_) => room.hideChatTranslation(message);
        if (displayMode == ChatTranslateDisplayMode.translationOnly) {
          actions['切换双语对照'] = (_) => AppSettingsController.instance.setChatTranslateDisplayMode(
                ChatTranslateDisplayMode.bilingual.storageValue,
              );
        }
      } else {
        actions['翻译'] = (_) => room.translateChatMessage(message);
      }
      return customContextMenuBuilder(context, state, actions);
    };
  }

  Widget _noContextMenu(BuildContext context, EditableTextState state) {
    return const SizedBox.shrink();
  }

  /// 与 `SelectableText` 的默认菜单等价（框架里那份 `_defaultContextMenuBuilder`
  /// 是私有的，这里照抄它唯一的一行），保持原气泡样式的文本菜单行为。
  Widget _defaultContextMenu(BuildContext context, EditableTextState state) {
    return AdaptiveTextSelectionToolbar.editableText(editableTextState: state);
  }

  Widget buildSuperChats() {
    return KeepAliveWrapper(
      child: Obx(
        () => ListView.separated(
          padding: AppStyle.edgeInsetsA12,
          itemCount: room.superChats.length,
          separatorBuilder: (_, i) => AppStyle.vGap12,
          itemBuilder: (_, i) {
            var item = room.superChats[i];
            return SuperChatCard(item);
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
  Widget buildSettings(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: AppStyle.edgeInsetsA12.copyWith(bottom: 16),
      children: [
        Obx(
          () => Visibility(
            visible: controller.autoExitEnable.value,
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: M3EShape.radiusLarge,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.timer_outlined,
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
              Obx(
                () => SettingsSwitch(
                  title: "当前房间自动翻译",
                  subtitle: "使用哔哩哔哩 Index-Translate 免费接口",
                  value: room.isChatAutoTranslateActive,
                  onChanged: (_) => room.toggleChatAutoTranslate(),
                ),
              ),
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

  Widget buildFollowList() {
    return Obx(
      () => Stack(
        children: [
          RefreshIndicator(
            onRefresh: FollowService.instance.refresh,
            child: ListView.builder(
              itemCount: FollowService.instance.liveList.length,
              itemBuilder: (_, i) {
                var item = FollowService.instance.liveList[i];
                return Obx(() => _buildFollowRow(item));
              },
            ),
          ),
          // 开播状态还没到（冷启动直接进直播间时 onInit 触发的那一轮）：
          // 空列表不等于「没人播」，先给加载反馈，别让人以为关注丢了。
          if (FollowService.instance.updating.value && FollowService.instance.liveList.isEmpty)
            const Positioned.fill(
              child: IgnorePointer(child: Center(child: M3ELoadingIndicator())),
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
      icon: const Icon(Icons.playlist_add),
    );
  }

  /// AppBar 右上角。原先那颗「更多」的清单已并入 OSD 的 `⋮`（见
  /// `player_controls.dart` 里窗口化宿主的 `menuItems`），这里只剩聊天面板开关：
  /// 标题栏是这个面板唯一的常驻入口——OSD 会随播放自动隐藏，收起来以后就再也
  /// 找不到地方把它叫回来。
  ///
  /// 只在横屏出现：竖屏的聊天在视频下方，没有「右侧面板」可收。
  List<Widget> buildAppbarActions({required bool showChatToggle}) {
    if (!showChatToggle) {
      return const [];
    }
    return [
      Obx(() {
        final visible = controller.sidebarVisible.value;
        return IconButton(
          key: const ValueKey("live-room-chat-toggle"),
          // tooltip 说的是**按下去会发生什么**，与图标方向同一侧语义：面板开着
          // 时箭头朝右＝收进右边，关掉时朝左＝从右边展开。
          tooltip: visible ? "收起右侧聊天面板" : "展开右侧聊天面板",
          onPressed: controller.toggleSidebar,
          icon: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (child, animation) => ScaleTransition(
              scale: animation,
              child: FadeTransition(opacity: animation, child: child),
            ),
            child: Icon(
              visible ? Icons.keyboard_double_arrow_right : Icons.keyboard_double_arrow_left,
              key: ValueKey(visible),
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
    final scheme = Theme.of(context).colorScheme;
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
                duration: M3EMotion.durationOf(context, M3EMotion.fast),
                curve: M3EMotion.emphasizedDecelerate,
                width: active ? 2 : 1,
                color: active ? scheme.primary.withValues(alpha: 0.45) : scheme.outlineVariant.withValues(alpha: 0.45),
              ),
              AnimatedContainer(
                duration: M3EMotion.durationOf(context, M3EMotion.fast),
                curve: M3EMotion.emphasizedDecelerate,
                width: active ? 4 : 0,
                height: active ? 36 : 0,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: M3EShape.radiusFull,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 可收起的右侧聊天面板。
///
/// 收起只动**宽度**、内容保持展开时的排版（`OverflowBox` 固定按目标宽度布局再
/// `ClipRect` 裁掉），所以动画途中聊天气泡不会跟着变窄重排——宽度从 320 掉到 0
/// 的 220ms 里若实时重排，每一帧的文字回流与滚动位置跳动比「面板滑出去」更显眼。
///
/// 宽度由动画自己插值，不用 `AnimatedContainer`：拖分隔条时 [width] 每帧都在变，
/// 隐式动画会去追一个一直在跑的目标，手感会发黏。
class CollapsibleSidebar extends StatefulWidget {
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
  State<CollapsibleSidebar> createState() => _CollapsibleSidebarState();
}

class _CollapsibleSidebarState extends State<CollapsibleSidebar> with SingleTickerProviderStateMixin {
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
  void didUpdateWidget(covariant CollapsibleSidebar oldWidget) {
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
    return AnimatedBuilder(
      animation: _progress,
      child: widget.child,
      builder: (context, child) {
        final width = widget.width * _progress.value;
        // 宽度到 0 也不摘掉 child：聊天列表的状态（滚动位置、局部 State）应该在
        // 再展开时还在，而这里一换 `SizedBox.shrink` 就会把整棵子树卸载。
        //
        // 但只裁剪是不够的：`ClipRect` 不管语义、焦点与 Ticker，收起后 Tab 仍能
        // 走到看不见的聊天控件、读屏仍会念整片聊天、加载动画也还在出帧。收起期间
        // 一并停掉这四条通路（与 `widgets/ticker_offstage.dart` 同一思路），展开
        // 时立刻恢复。
        return SizedBox(
          width: width,
          child: ClipRect(
            child: OverflowBox(
              // 左对齐：面板宽度收缩时内容跟着交界线一起往右滑出去，
              // 而不是先被画面从左边盖住一半。
              alignment: Alignment.centerLeft,
              minWidth: widget.width,
              maxWidth: widget.width,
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
    required this.tabs,
    required this.views,
  });

  /// 页主格：Tab 页码挂它身上（与快捷键读的同一个对象）。
  final LiveRoomController page;

  final List<Widget> tabs;
  final List<Widget> views;

  @override
  State<_ChatTabs> createState() => _ChatTabsState();
}

class _ChatTabsState extends State<_ChatTabs> with SingleTickerProviderStateMixin {
  late final TabController _controller;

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
    _controller = TabController(
      length: widget.tabs.length,
      vsync: this,
      // 从共享页码起建：聊天抽屉每次打开都重建，不读它就只能回到「聊天」。
      initialIndex: widget.page.chatTab.value.clamp(0, widget.tabs.length - 1),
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
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.35),
                width: 0.8,
              ),
            ),
          ),
          child: TabBar(
            controller: _controller,
            onTap: (_) => M3EHaptics.selection(),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            indicatorSize: TabBarIndicatorSize.tab,
            indicatorPadding: EdgeInsets.zero,
            indicator: BoxDecoration(
              color: scheme.secondaryContainer,
              borderRadius: M3EShape.radiusFull,
            ),
            dividerColor: Colors.transparent,
            splashBorderRadius: M3EShape.radiusFull,
            labelColor: scheme.onSecondaryContainer,
            unselectedLabelColor: scheme.onSurfaceVariant,
            labelStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
            unselectedLabelStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
            labelPadding: EdgeInsets.zero,
            tabs: widget.tabs,
          ),
        ),
        Expanded(
          child: TabBarView(controller: _controller, children: widget.views),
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
  static const Duration _kDuration = Duration(milliseconds: 200);

  AnimationController? _controller;
  Animation<double>? _opacity;
  Animation<Offset>? _offset;

  @override
  void initState() {
    super.initState();
    // 只在元素第一次挂载时决定，之后外层因新消息重建多少次都不变：若在
    // build 里判断，动画跑一半就会被换回静态内容、直接闪到终态。
    final claimed = widget.room.claimChatMessageEntrance(widget.message);
    if (!claimed) {
      return;
    }
    final controller = AnimationController(vsync: this, duration: _kDuration)..forward();
    _controller = controller;
    _opacity = controller.drive(CurveTween(curve: Curves.easeOutCubic));
    _offset = controller.drive(
      Tween<Offset>(
        begin: const Offset(0, .25),
        end: Offset.zero,
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final opacity = _opacity;
    final offset = _offset;
    if (opacity == null || offset == null) {
      return widget.child;
    }
    return FadeTransition(
      opacity: opacity,
      child: SlideTransition(position: offset, child: widget.child),
    );
  }
}

/// 聊天气泡：未翻译时严格保持单个 `SelectableText` 与单个带 `BoxDecoration` 的气泡 `Container`。
///
/// 桌面端悬停气泡行时，右侧轻量显现翻译快捷图标，无需先选中文字再右键。
class _ChatMessageBubble extends StatefulWidget {
  const _ChatMessageBubble({
    required this.room,
    required this.message,
    required this.repeatCountSpans,
    required this.contextMenuBuilderFactory,
    required this.defaultContextMenu,
  });

  final LiveRoomController room;
  final LiveMessage message;
  final List<InlineSpan> Function(LiveMessage) repeatCountSpans;
  final Widget Function(BuildContext, EditableTextState) Function(
    LiveMessage message, {
    required Widget Function(BuildContext, EditableTextState) fallback,
    ChatTranslationEntry? entry,
    ChatTranslateDisplayMode displayMode,
  }) contextMenuBuilderFactory;
  final Widget Function(BuildContext, EditableTextState) defaultContextMenu;

  @override
  State<_ChatMessageBubble> createState() => _ChatMessageBubbleState();
}

class _ChatMessageBubbleState extends State<_ChatMessageBubble> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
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
          fallback: widget.defaultContextMenu,
          entry: entry,
          displayMode: displayMode,
        );

        final translatedText = entry?.status == ChatTranslationStatus.translated ? entry?.translatedText?.trim() : null;
        final isTranslated = translatedText != null && translatedText.isNotEmpty;
        final isManualLoading = entry?.status == ChatTranslationStatus.translating && (entry?.manual == true);
        final isManualFailed = entry?.status == ChatTranslationStatus.failed && (entry?.manual == true);

        Widget buildOriginalText() => SelectableText.rich(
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
              contextMenuBuilder: menuBuilder,
            );

        final Widget content;
        if (isTranslated && displayMode == ChatTranslateDisplayMode.translationOnly) {
          content = SelectableText.rich(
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
            contextMenuBuilder: menuBuilder,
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
                        child: SelectableText(
                          translatedText,
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: (fontSize * 0.92).clamp(10.0, 34.0),
                            height: 1.3,
                          ),
                          contextMenuBuilder: menuBuilder,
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
                  color: theme.brightness == Brightness.dark ? scheme.surfaceContainerHigh : scheme.surfaceContainerLow,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(M3EShape.extraSmall),
                    topRight: Radius.circular(M3EShape.large),
                    bottomLeft: Radius.circular(M3EShape.large),
                    bottomRight: Radius.circular(M3EShape.large),
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: content,
              ),
            ),
            if (_hovering && canTranslate)
              Padding(
                padding: const EdgeInsets.only(left: 2),
                child: IconButton(
                  tooltip: isTranslated ? "隐藏译文" : "翻译",
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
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

/// 聊天区右下角快捷翻译按钮：单击切换当前房间自动翻译，长按打开快捷设置面板。
class _ChatTranslateQuickButton extends StatelessWidget {
  const _ChatTranslateQuickButton({required this.room});

  final LiveRoomController room;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Obx(() {
      final active = room.isChatAutoTranslateActive;
      final backoff =
          Get.isRegistered<ChatTranslationService>() && ChatTranslationService.instance.autoBackoffActive.value;
      final tooltip = active ? (backoff ? "聊天翻译限流冷却中，稍后自动恢复" : "关闭当前房间聊天翻译（长按设置）") : "开启当前房间聊天翻译（长按设置）";

      return Tooltip(
        message: tooltip,
        child: Material(
          color: active ? scheme.primaryContainer : scheme.surfaceContainerHighest.withValues(alpha: 0.9),
          shape: const CircleBorder(),
          elevation: 1,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () {
              M3EHaptics.selection();
              final enabled = room.toggleChatAutoTranslate();
              SmartDialog.showToast(enabled ? "已开启当前房间聊天翻译" : "已关闭当前房间聊天翻译");
            },
            onLongPress: () {
              M3EHaptics.medium();
              _showChatTranslateQuickSheet(context, room);
            },
            child: SizedBox(
              width: 36,
              height: 36,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(
                    Remix.translate_2,
                    size: 18,
                    color: active ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                  ),
                  if (active && backoff)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.orange,
                          shape: BoxShape.circle,
                        ),
                        child: const SizedBox(width: 7, height: 7),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }
}

void _showChatTranslateQuickSheet(BuildContext context, LiveRoomController room) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (sheetContext) {
      final settings = AppSettingsController.instance;
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 12),
              child: Text(
                "聊天区翻译",
                style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            SettingsCard(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Obx(
                    () => SettingsSwitch(
                      title: "当前房间自动翻译",
                      subtitle: "使用哔哩哔哩 Index-Translate 免费接口",
                      value: room.isChatAutoTranslateActive,
                      onChanged: (_) => room.toggleChatAutoTranslate(),
                    ),
                  ),
                  AppStyle.divider,
                  Obx(
                    () => SettingsMenu<int>(
                      title: "译文展示",
                      value: settings.chatTranslateDisplayMode.value,
                      valueMap: ChatTranslateDisplayMode.menuMap,
                      onChanged: settings.setChatTranslateDisplayMode,
                    ),
                  ),
                  AppStyle.divider,
                  Obx(
                    () => SettingsMenu<String>(
                      title: "目标语言",
                      value: settings.chatTranslateTargetLang.value,
                      valueMap: ChatTranslationLanguage.menuMap,
                      onChanged: settings.setChatTranslateTargetLang,
                    ),
                  ),
                  AppStyle.divider,
                  Obx(
                    () => SettingsMenu<String>(
                      title: "翻译模型",
                      value: settings.chatTranslateModel.value,
                      valueMap: IndexTranslateModel.menuMap,
                      onChanged: settings.setChatTranslateModel,
                    ),
                  ),
                ],
              ),
            ),
            const BottomPadding(minimum: 8),
          ],
        ),
      );
    },
  );
}
