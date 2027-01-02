import 'dart:io';

import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/models/shortcut_binding.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_surfaces.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';
import 'package:simple_live_app/modules/live_room/player/player_glyphs.dart';
import 'package:simple_live_app/modules/live_room/player/player_mouse_gestures.dart';
import 'package:simple_live_app/modules/live_room/player/player_osd_overlay.dart';
import 'package:simple_live_app/modules/live_room/player/player_tooltip.dart';
import 'package:simple_live_app/modules/settings/appstyle_settings/appstyle_setting_controller.dart';
import 'package:window_manager/window_manager.dart';

import 'live_player_osd.dart';

/// 播放器内的加载浮层：M3E 变形图形 + 压暗遮罩。
///
/// 起播后画面已有内容，只浮一个图形会像贴片一样压在冻结画面上，看不出
/// 「正在等流」的意图；遮罩把画面压暗，图形才成为唯一的主角。进房等详情时
/// 底下本来就是黑的，这层不可见——所以不必再按「有没有画面」分两档。
/// 遮罩取 46%，与全局 SmartDialog 的整窗遮罩同档。
///
/// 只画在**这一路播放器**的范围内：单画面是整个视频区，多开时是各自那一格，
/// 谁的流在等就压暗谁，从不覆盖整窗。
class PlayerLoadingOverlay extends StatelessWidget {
  const PlayerLoadingOverlay({super.key, this.size = 48});

  /// 图形边长。多开格子最矮只有 ~135px，48 会占掉近半高，所以按格子缩小。
  final double size;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0x75000000),
      child: Center(child: ActivityIndicator(size: size.clamp(16.0, 36.0), color: AppPalette.white)),
    );
  }
}

/// mpv 打开失败后 buffering 可能仍为 true，优先显示本路的终态。
Widget buildPlaybackOverlay(LiveRoomController controller, {double size = 48}) {
  return Obx(() {
    final message = controller.errorMsg.value;
    if (message.isNotEmpty) {
      return Center(
        child: Text(message, style: const TextStyle(color: AppPalette.white)),
      );
    }
    return StreamBuilder<bool>(
      stream: controller.player.stream.buffering,
      initialData: controller.player.state.buffering,
      builder: (_, s) => (s.data ?? false) ? PlayerLoadingOverlay(size: size) : const SizedBox.shrink(),
    );
  });
}

Widget playerControls(VideoState videoState, LiveRoomController controller) {
  return Obx(() {
    return controller.fullScreenState.value
        ? buildFullControls(videoState, controller)
        : _windowedControls(
            videoState,
            controller,
            desktop: AppSettingsController.isDesktop,
          );
  });
}

/// Android 系统 PiP 的原生控件位于 Activity 之上，应用只提供纯视频层。
///
/// 桌面端的 `PlayerHost.smallWindow` 是应用自己的窗口化全屏，仍走自绘 OSD；
/// 只有由系统接管的移动端 PiP 才返回空控件，避免拦截原生播放/关闭/全屏操作。
Widget playerVideoControls(
  VideoState videoState,
  LiveRoomController controller, {
  required bool systemManagedControls,
}) {
  if (systemManagedControls) {
    return const SizedBox.shrink(
      key: ValueKey('player-system-managed-pip-controls'),
    );
  }
  return playerControls(videoState, controller);
}

Widget buildDragToMoveArea({required Widget child}) {
  return (!Platform.isAndroid && !Platform.isIOS) ? DragToMoveArea(child: child) : child;
}

/// 手势提示那块黑底圆角卡片（`gestureTipText` 非空时浮在画面正中）。
///
/// 两个桌面 builder、两个移动 builder 与多开格子共用一份；之前它在 `buildFullControls` 与
/// `buildControls` 各写了一遍，逐字相同。提出来不是改行为，是消重复——
/// 移动路径的渲染与原来逐位一致。
///
/// [compact] 给多开格子：每格只有一两百 px 高，18px 字号会占掉小半格。
Widget buildPlayerCenterTip(
  LiveRoomController controller, {
  bool compact = false,
}) {
  return Container(
    padding: EdgeInsets.symmetric(
      horizontal: compact ? 12 : 18,
      vertical: compact ? 6 : 10,
    ),
    decoration: BoxDecoration(
      color: const Color(0xCC1C1B1F),
      borderRadius: BorderRadius.circular(
        compact ? AppCorner.sm : AppCorner.md,
      ),
    ),
    child: Text(
      controller.gestureTipText.value,
      style: TextStyle(
        fontSize: compact ? 13 : 17,
        fontWeight: FontWeight.w600,
        color: AppPalette.white,
        fontFeatures: kTabularFigures,
      ),
    ),
  );
}

/// 桌面宿主的鼠标手势层——**本文件里所有桌面上层入口的唯一策略点**。
///
/// 全屏与窗口化接全套（右键应用内全屏、中键 OS 全屏、竖向拖拽+滚轮调音量），
/// 差别只在竖向拖动的检测方式：全屏外层套着 `DragToMoveArea`，必须用 2px 的
/// 识别器抢在它的 pan 之前认领；窗口化没有竞争的 pan，走裸 `Listener`。
/// 小窗只接滚轮（外层同样有拖窗 pan，装了识别器整窗就竖着拖不动）；
/// 多开格子不挂：格子上没有全屏形态、滚轮与拖拽也已由各自的音量颗承接。
Widget _wrapDesktopMouseGestures({
  required LiveRoomController controller,
  required PlayerHost host,
  required Widget child,
}) {
  if (host == PlayerHost.smallWindow) {
    return PlayerMouseGestureLayer(
      controller: controller,
      fullGestures: false,
      child: child,
    );
  }
  if (host == PlayerHost.tile) {
    return child;
  }
  return PlayerMouseGestureLayer(
    controller: controller,
    competesWithWindowDrag: host == PlayerHost.fullscreen,
    child: child,
  );
}

Widget _windowedControls(
  VideoState videoState,
  LiveRoomController controller, {
  required bool desktop,
}) {
  final gestures = GestureDetector(
    behavior: HitTestBehavior.translucent,
    onTap: controller.onTap,
    onDoubleTapDown: controller.onDoubleTap,
    onVerticalDragStart: desktop ? null : controller.onVerticalDragStart,
    onVerticalDragUpdate: desktop ? null : controller.onVerticalDragUpdate,
    onVerticalDragEnd: desktop ? null : controller.onVerticalDragEnd,
    child: MouseRegion(
      onEnter: controller.onEnter,
      child: const SizedBox.expand(),
    ),
  );
  return Stack(
    children: [
      buildDanmuView(videoState, controller),
      buildPlaybackOverlay(controller),
      Positioned.fill(
        child: desktop
            ? _wrapDesktopMouseGestures(
                controller: controller,
                host: PlayerHost.windowed,
                child: gestures,
              )
            : gestures,
      ),
      Positioned.fill(
        child: LivePlayerOsd(
          host: PlayerHost.windowed,
          page: controller,
          target: controller,
          onInteract: controller.showControls,
        ),
      ),
      Obx(
        () => Offstage(
          offstage: !controller.showGestureTip.value,
          child: Center(child: buildPlayerCenterTip(controller)),
        ),
      ),
      Positioned.fill(child: buildOsdOverlay(videoState.context, controller)),
    ],
  );
}

Widget buildFullControls(VideoState videoState, LiveRoomController controller) {
  final desktop = AppSettingsController.isDesktop;
  return Obx(() {
    final host = controller.smallWindowState.value ? PlayerHost.smallWindow : PlayerHost.fullscreen;
    final visible = controller.showControlsState.value;
    final hideCursor = desktop && host == PlayerHost.fullscreen && !visible && !controller.lockControlsState.value;
    final gestures = GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: controller.onTap,
      onDoubleTapDown: controller.onDoubleTap,
      onLongPress: () {
        if (!controller.lockControlsState.value) showFollowUser(controller, context: videoState.context);
      },
      onVerticalDragStart: desktop ? null : controller.onVerticalDragStart,
      onVerticalDragUpdate: desktop ? null : controller.onVerticalDragUpdate,
      onVerticalDragEnd: desktop ? null : controller.onVerticalDragEnd,
      child: MouseRegion(
        cursor: hideCursor ? SystemMouseCursors.none : MouseCursor.defer,
        onHover: (event) => controller.onHover(event, videoState.context),
        child: const SizedBox.expand(),
      ),
    );
    return buildDragToMoveArea(
      child: Stack(
        children: [
          buildDanmuView(videoState, controller),
          buildPlaybackOverlay(controller),
          Positioned.fill(
            child: desktop
                ? _wrapDesktopMouseGestures(
                    controller: controller,
                    host: host,
                    child: gestures,
                  )
                : gestures,
          ),
          Positioned.fill(
            child: SafeArea(
              child: LivePlayerOsd(
                host: host,
                page: controller,
                target: controller,
                onInteract: controller.showControls,
              ),
            ),
          ),
          if (visible && !controller.editingLayout.value)
            Positioned.fill(
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      buildLockButton(controller),
                      buildLockButton(controller),
                    ],
                  ),
                ),
              ),
            ),
          Obx(
            () => Offstage(
              offstage: !controller.showGestureTip.value,
              child: Center(child: buildPlayerCenterTip(controller)),
            ),
          ),
          Positioned.fill(
            child: buildOsdOverlay(videoState.context, controller),
          ),
        ],
      ),
    );
  });
}

/// OSD 统计浮层（Flutter 自绘，开关开启时显示）。
///
/// 竖屏窄屏非全屏时不在这里画：视频区只有 16:9 的一条，表单会盖住整个画面；
/// 改由页面在视频下方承载（[buildPageOsdOverlay]）。
Widget buildOsdOverlay(BuildContext context, LiveRoomController controller) {
  return Obx(
    () => controller.showOSDStats.value && !usePageOsdHost(context, controller)
        ? PlayerOsdOverlay(
            controller: controller,
            onClose: () => controller.showOSDStats.value = false,
          )
        : const SizedBox.shrink(),
  );
}

/// 页面级 OSD 宿主：窄屏竖屏非全屏时落在视频下方，盖聊天区而不是画面。
///
/// 尺寸与安全区由调用方的摆放位置决定（视频下沿到页面底部），
/// 这里只负责显隐与关闭；其余宿主继续用 [buildOsdOverlay]。
Widget buildPageOsdOverlay(
  BuildContext context,
  LiveRoomController controller,
) {
  return Obx(
    () => controller.showOSDStats.value && usePageOsdHost(context, controller)
        ? PlayerOsdOverlay(
            controller: controller,
            onClose: () => controller.showOSDStats.value = false,
          )
        : const SizedBox.shrink(),
  );
}

/// 左右两侧的锁定按钮。
///
/// 提示语按**动作**描述（锁定 / 解锁），与图标表示的**状态**相反，
/// 和系统「返回」按钮那类 tooltip 的习惯一致。
Widget buildLockButton(LiveRoomController controller) {
  return Center(
    child: shortcutTooltip(
      label: controller.lockControlsState.value ? "解锁" : "锁定",
      shortcut: PlayerShortcut.lockControls,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          controller.setLockState();
        },
        child: Container(
          decoration: BoxDecoration(
            color: AppPalette.black45,
            borderRadius: AppStyle.radius8,
          ),
          width: 40,
          height: 40,
          child: Center(
            child: GlyphIcon(
              controller.lockControlsState.value ? PlayerGlyphs.lock : PlayerGlyphs.lockOpen,
              color: AppPalette.white,
              size: 20,
            ),
          ),
        ),
      ),
    ),
  );
}

Widget buildDanmuView(VideoState videoState, LiveRoomController controller) {
  var padding = MediaQuery.of(videoState.context).padding;
  return Positioned.fill(
    top: padding.top,
    bottom: padding.bottom,
    // 弹幕字号按**弹幕区真实高度**换算（不再是整窗外框高度，也不等窗口事件）：
    // LayoutBuilder 拿到的就是弹幕画布实际占用的高，窗口拖动、全屏切换、侧栏收放
    // 都会走到这里；Obx 再订阅与字号相关的设置 → 开关/基准字号/灵敏度改动当场重算。
    child: LayoutBuilder(
      builder: (context, constraints) => Obx(() {
        final settings = AppSettingsController.instance;
        final rawSize = settings.danmuSize.value;
        final areaHeight = constraints.maxHeight;
        // 小窗（PiP）恢复原始字号：窗口缩到几百像素时按比例缩放会小到看不清
        final clampOn = settings.danmakuFontClamped.value && !controller.smallWindowState.value;
        final scaledSize = (clampOn && areaHeight > 0 && areaHeight.isFinite)
            ? Utils.scaleValue(
                value: rawSize,
                playerH: areaHeight,
                designH: 720.0,
                upSens: settings.danmakuFontClampUpSens.value / 10,
                downSens: settings.danmakuFontClampDownSens.value / 10,
                minSize: 8,
                maxSize: 48,
              )
            : rawSize;
        // 多开格子：按格字号由 MultiPlaySession 下发（override 优先于这里算出的值）
        controller.danmakuView ??= DanmakuScreen(
          createdController: controller.initDanmakuController,
          option: DanmakuOption(
            fontSize: controller.danmakuFontSizeOverride ?? scaledSize,
            area: AppSettingsController.instance.danmuArea.value,
            duration: AppSettingsController.instance.danmuSpeed.value,
            opacity: AppSettingsController.instance.danmuOpacity.value,
            strokeWidth: AppSettingsController.instance.danmuStrokeWidth.value,
            fontWeight: AppSettingsController.instance.danmuFontWeight.value,
            fontFamily: AppStyleSettingController.instance.curFontName.value,
          ),
        );
        // build 期间不改状态，排到帧后；多开时由按格路径接管，这里跳过
        if (!controller.multiPlayActive) {
          final target = scaledSize;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            controller.applyAreaDanmakuFontSize(target);
          });
        }
        return Offstage(
          offstage: !controller.showDanmakuState.value,
          child: Padding(
            padding: controller.fullScreenState.value
                ? EdgeInsets.only(
                    top: AppSettingsController.instance.danmuTopMargin.value,
                    bottom: AppSettingsController.instance.danmuBottomMargin.value,
                  )
                : EdgeInsets.zero,
            child: controller.danmakuView!,
          ),
        );
      }),
    ),
  );
}
