/// 播放器弹层的「本体」层：右侧抽屉／底部抽屉里真正放的那份内容。
///
/// 单独成文件是为了依赖方向：`player_action_views.dart` 的执行层要开这几个抽屉，
/// 而抽屉原先住在渲染层 `player_controls.dart` 里，views 一 import controls 就绕成
/// `views -> controls -> player_action_bar -> views` 这个环（Dart 允许它编译，但
/// renderer 与 views 之间再也说不清谁依赖谁）。本体归本体层：这一层只依赖 controller
/// 和容器 API，渲染层反过来 import 它，环即断开。
///
/// 约定：每个 `show*` 只决定「用哪种容器」，本体不猜宿主——调用方（`invokePlayerAction`
/// 与各条 builder）按 `usesRightPanelSurface(host)` 传 [rightPanel]，竖屏主播另外有一条
/// 既有兜底：画面又窄又高，右侧面板会盖住直播内容，所以恒落底部抽屉。
/// 容器里的清单一律向 controller 取（`buildScaleModeRadioList`、`buildDanmuSettingsBody`），
/// 同一个动作在两种容器下才是同一份内容。
library;

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/models/layout/live_room_panel_layout.dart';
import 'package:simple_live_app/models/layout/multi_play_layout.dart';
import 'package:simple_live_app/models/shortcut_binding.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_shortcut_dismiss.dart';
import 'package:simple_live_app/modules/live_room/player/player_tooltip.dart';
import 'package:simple_live_app/modules/live_room/player/recording_ui.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/widgets/desktop_refresh_button.dart';
import 'package:simple_live_app/widgets/prism_refresh_view.dart';
import 'package:simple_live_app/widgets/status/app_loadding_widget.dart';
import 'package:simple_live_app/widgets/follow_user_item.dart';

/// 按当前视口几何算出面板容器形态（桌面与移动端同一口径）。
///
/// [context] 缺省时回退 `Get.context`；两者都没有（测试环境）时按底部抽屉处理。
LiveRoomPanelLayout liveRoomPanelLayoutOf(
  LiveRoomController? controller, {
  BuildContext? context,
}) {
  final ctx = context ?? AppRouter.maybeContext;
  if (ctx == null) {
    return const LiveRoomPanelLayout(useRightPanel: false);
  }
  final media = MediaQuery.of(ctx);
  final page = controller?.multiPlay.page;
  final sidebarWidth = Get.isRegistered<AppSettingsController>()
      ? AppSettingsController.instance.roomSidebarWidth.value
      : kMultiPlayChromeWidth;
  return resolveLiveRoomPanelLayout(
    viewportSize: media.size,
    topPadding: media.padding.top,
    fullScreen: page?.fullScreenState.value ?? false,
    sidebarVisible: page?.sidebarVisible.value ?? false,
    desiredSidebarWidth: sidebarWidth,
    multiPlayRows: (controller?.multiPlay.isActive ?? false) ? controller!.multiPlay.slots.length : 1,
  );
}

/// 直播间所有弹层的统一容器入口：横屏右侧面板，竖屏限高底部抽屉。
///
/// 右侧面板走 keepSingle：面板之间切换是原地换内容，不要先 hide 再 show。
void showLiveRoomPanel({
  LiveRoomController? controller,
  required String title,
  Widget? titleTrailing,
  required Widget Function(VoidCallback dismiss) builder,
  double rightPanelWidth = kDefaultLiveRoomRightPanelWidth,
  BuildContext? context,
  bool? rightPanel,
  PlayerShortcut? bottomSheetDismissShortcut,
}) {
  final layout = liveRoomPanelLayoutOf(controller, context: context);
  final useRight = rightPanel ?? layout.useRightPanel;
  if (useRight) {
    Utils.showRightDialog(
      title: title,
      titleTrailing: titleTrailing,
      width: rightPanelWidth,
      matchWidth: layout.rightPanelMatchWidth,
      child: builder(Utils.hideRightDialog),
    );
    return;
  }
  Widget body = builder(AppRouter.pop);
  if (bottomSheetDismissShortcut != null) {
    body = dismissOnShortcut(bottomSheetDismissShortcut, body);
  }
  Utils.showBottomSheet(
    title: title,
    titleTrailing: titleTrailing,
    maxHeight: layout.bottomSheetMaxHeight,
    child: body,
  );
}

bool _useRight(
  LiveRoomController controller,
  BuildContext? context,
  bool? rightPanel,
) =>
    rightPanel ?? liveRoomPanelLayoutOf(controller, context: context).useRightPanel;

void showLinesInfo(
  LiveRoomController controller, {
  BuildContext? context,
  bool? rightPanel,
}) =>
    showQualityLineInfo(controller, context: context, rightPanel: rightPanel);

void showQualitesInfo(
  LiveRoomController controller, {
  BuildContext? context,
  bool? rightPanel,
}) =>
    showQualityLineInfo(controller, context: context, rightPanel: rightPanel);

/// 清晰度与线路共用一个面板，内部按两个分区分别选择。
void showQualityLineInfo(
  LiveRoomController controller, {
  BuildContext? context,
  bool? rightPanel,
}) {
  showLiveRoomPanel(
    controller: controller,
    title: kQualityPanelTitle,
    context: context,
    rightPanel: rightPanel,
    bottomSheetDismissShortcut: PlayerShortcut.quality,
    builder: (dismiss) => controller.buildQualityLineList(onDismiss: dismiss),
  );
}

/// 弹幕设置弹层。
///
/// [perStreamerShield] 控制是否展示按主播屏蔽入口（桌面与多开格子为 true，移动端单画面为 false）。
void showDanmakuSettings(
  LiveRoomController controller, {
  bool perStreamerShield = false,
  BuildContext? context,
  bool? rightPanel,
}) {
  final useRight = _useRight(controller, context, rightPanel);
  showLiveRoomPanel(
    controller: controller,
    title: "弹幕设置",
    titleTrailing: const PlayerShortcutKeyCap(
      shortcut: PlayerShortcut.danmakuToggle,
      tone: ShortcutKeyCapTone.surface,
    ),
    context: context,
    rightPanel: useRight,
    builder: (dismiss) => ListView(
      padding: AppStyle.edgeInsetsA12,
      children: [
        // 右侧面板里再开屏蔽面板是 keepSingle 原地换内容，不先收起；底部抽屉则要先 Get.back。
        controller.buildDanmuSettingsBody(
          onDismiss: useRight ? () {} : dismiss,
          perStreamerShield: perStreamerShield,
        ),
      ],
    ),
  );
}

void showPlayerSettings(
  LiveRoomController controller, {
  BuildContext? context,
  bool? rightPanel,
}) =>
    showScaleModeInfo(controller, context: context, rightPanel: rightPanel);

/// 「画面尺寸」弹层。
void showScaleModeInfo(
  LiveRoomController controller, {
  BuildContext? context,
  bool? rightPanel,
}) {
  showLiveRoomPanel(
    controller: controller,
    title: controller.scaleModeSheetTitle,
    context: context,
    rightPanel: rightPanel,
    builder: (_) => ListView(
      padding: AppStyle.edgeInsetsV12,
      children: [controller.buildScaleModeRadioList()],
    ),
  );
}

/// 播放信息。
void showDebugInfoPanel(
  LiveRoomController controller, {
  BuildContext? context,
  bool? rightPanel,
}) {
  showLiveRoomPanel(
    controller: controller,
    title: "播放信息",
    context: context,
    rightPanel: rightPanel,
    builder: (_) => controller.buildDebugInfoBody(),
  );
}

/// 定时关闭（会话级，副格入口直接忽略）。
void showAutoExitPanel(
  LiveRoomController controller, {
  BuildContext? context,
  bool? rightPanel,
}) {
  if (controller.isSecondaryTile) {
    return;
  }
  if (AppSettingsController.instance.autoExitEnable.value && !controller.delayAutoExit.value) {
    AppOverlay.showToast("已设置了全局定时关闭");
    return;
  }
  showLiveRoomPanel(
    controller: controller,
    title: "定时关闭",
    context: context,
    rightPanel: rightPanel,
    builder: (_) => controller.buildAutoExitBody(),
  );
}

/// 当前主播弹幕／用户屏蔽。
void showFollowBlockShieldPanel(
  LiveRoomController controller, {
  bool blockWords = true,
  BuildContext? context,
  bool? rightPanel,
}) {
  showLiveRoomPanel(
    controller: controller,
    title: "当前主播${blockWords ? "弹幕" : "用户"}屏蔽",
    context: context,
    rightPanel: rightPanel,
    builder: (_) => controller.buildFollowBlockShieldBody(blockWords: blockWords),
  );
}

/// 自定义画面比例。
void showAspectRatioPanel(
  LiveRoomController controller, {
  BuildContext? context,
  bool? rightPanel,
}) {
  showLiveRoomPanel(
    controller: controller,
    title: "自定义缩放比例",
    context: context,
    rightPanel: rightPanel,
    builder: (dismiss) => controller.buildAspectRatioBody(onDismiss: dismiss),
  );
}

/// 当前录制控制面板。
void showRecordingControlPanel({
  LiveRoomController? controller,
  BuildContext? context,
  bool? rightPanel,
}) {
  final layout = liveRoomPanelLayoutOf(controller, context: context);
  showRecordingControlSheet(
    rightPanel: rightPanel ?? layout.useRightPanel,
    matchWidth: layout.rightPanelMatchWidth,
    bottomSheetMaxHeight: layout.bottomSheetMaxHeight,
  );
}

/// 已保存录像列表。
void showRecordingsPanel({
  LiveRoomController? controller,
  BuildContext? context,
  bool? rightPanel,
}) {
  final layout = liveRoomPanelLayoutOf(controller, context: context);
  showRecordingsSheet(
    rightPanel: rightPanel ?? layout.useRightPanel,
    matchWidth: layout.rightPanelMatchWidth,
    bottomSheetMaxHeight: layout.bottomSheetMaxHeight,
  );
}

/// 换台/关注列表那块右侧面板的标题。
///
/// 单独成常量是因为快捷键要认「此刻挂着的就是换台那块」（`G` 的开关语义），
/// 标题写在两处就会出现「改了一处、另一处再也认不出」。
const String kFollowUserPanelTitle = "关注列表";

/// 清晰度与线路面板标题（快捷键 `Q` 靠它判断「再按一次是收起」）。
const String kQualityPanelTitle = "清晰度与线路";

/// 换台/关注列表面板（全屏与多开格使用，窗口化无此入口）。
/// 行点击走 `resetRoom` 替换当前这一路，与 `showFollowUserSheet` 的多开加入语义区分。
void showFollowUser(
  LiveRoomController controller, {
  BuildContext? context,
  bool? rightPanel,
}) {
  showLiveRoomPanel(
    controller: controller,
    title: kFollowUserPanelTitle,
    context: context,
    rightPanel: rightPanel,
    bottomSheetDismissShortcut: PlayerShortcut.pick,
    builder: (dismiss) => Obx(
      () => Stack(
        children: [
          PrismRefreshView(
            onRefresh: FollowService.instance.refresh,
            slivers: [
              SliverList.builder(
                itemCount: FollowService.instance.liveList.length,
                itemBuilder: (_, i) {
                  var item = FollowService.instance.liveList[i];
                  return Obx(
                    () => FollowUserItem(
                      item: item,
                      playing: controller.rxSite.value.id == item.siteId && controller.rxRoomId.value == item.roomId,
                      onTap: () {
                        dismiss();
                        controller.confirmAndResetRoom(
                          Sites.allSites[item.siteId]!,
                          item.roomId,
                        );
                      },
                    ),
                  );
                },
              ),
            ],
          ),
          if (FollowService.instance.updating.value && FollowService.instance.liveList.isEmpty)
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
                  refreshing: FollowService.instance.updating.value,
                  onPressed: FollowService.instance.refresh,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
