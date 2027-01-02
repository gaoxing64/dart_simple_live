import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/player/live_player_osd.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_surfaces.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_views.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';
import 'package:simple_live_app/modules/live_room/player/player_controls.dart';
import 'package:simple_live_app/modules/live_room/player/player_fit.dart';
import 'package:simple_live_app/modules/live_room/player/recording_ui.dart';

/// 每个窗格仅提供视频、手势和宿主信息，控件由共享骨架布局。
class MultiPlayTile extends StatelessWidget {
  const MultiPlayTile({
    super.key,
    required this.page,
    required this.tile,
    required this.index,
    required this.focused,
    required this.chromeVisible,
    required this.onInteract,
  });

  /// 页面主格：全屏是窗口级操作，只能由它来开。
  final LiveRoomController page;

  /// 本格自己的 controller。
  final LiveRoomController tile;

  final int index;

  final bool focused;

  /// 是否显示底部信息条。由网格统一控制：鼠标在网格里动一下，四路一起出现，
  /// 停手几秒一起隐去。
  final bool chromeVisible;

  /// 本格被交互时通知网格——把「自动隐藏」的倒计时续上（打开菜单时尤其需要）。
  final VoidCallback onInteract;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: AppPalette.black,
        borderRadius: AppStyle.radius8,
        border: Border.all(
          color: focused ? colorScheme.primary : AppPalette.white12,
          width: focused ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(child: Obx(_buildVideo)),
          Positioned.fill(child: _buildStates()),
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                onInteract();
                page.multiPlay.focusSlot(index);
              },
              onLongPressStart: (d) async {
                // 长按＝换这一格（与格子信息胶囊里那颗 ▾ 同一份菜单内容）。
                // 走 `showFollowPickMenu`（长按点当锚点的 `showMenu`）而不是给 ▾ 那颗
                // 按钮加 GlobalKey：本 widget 是 StatelessWidget，键每次 build 都是新的，
                // `showButtonMenu().then` 会因重挂载把选中结果静默丢掉。
                onInteract();
                final user = await showFollowPickMenu(
                  context: context,
                  position: d.globalPosition,
                  entries: tile.multiPlay.buildSwitchEntries(),
                );
                if (user != null) {
                  pickFollowUser(tile, user);
                }
              },
              onDoubleTap: () {
                // 双击切换全屏，与单画面「双击视频」一致：进得去也出得来。
                // 之前只调 enterFullScreen，进了全屏再双击还是「进全屏」，
                // 于是只能靠 ESC 退出——和单画面割裂。
                //
                // 双击时 Flutter 会先派发一次 onTap（焦点已落在这一格），这里再显式
                // 设一次只是不依赖那个行为。
                page.multiPlay.focusSlot(index);
                if (page.fullScreenState.value) {
                  page.exitFull();
                } else {
                  page.enterFullScreen();
                }
              },
            ),
          ),
          Positioned.fill(
            child: LivePlayerOsd(
              page: page,
              target: tile,
              host: PlayerHost.tile,
              tileIndex: index,
              visible: chromeVisible,
              onInteract: onInteract,
            ),
          ),
          Positioned(
            top: 6,
            left: 8,
            child: RecordingStatusBadge(
              tileId: tile.tileId,
              compact: true,
              onTap: () => showRecordingControlPanel(controller: page, context: context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVideo() {
    // 订阅本格的覆盖值：它变了这格的外框比例要跟着重建（updateScaleMode 只改 state，
    // 初始参数不变的话、下一次重建又会回到旧值）。
    final fit = resolvePlayerFit(tile.effectiveScaleMode);
    return Video(
      key: tile.globalPlayerKey,
      controller: tile.videoController,
      pauseUponEnteringBackgroundMode: tile.pauseOnBackground,
      resumeUponEnteringForegroundMode: tile.pauseOnBackground,
      // 弹幕层必须在 controls 里：buildDanmuView 返回的是 Positioned.fill，
      // 直接当 controls 的返回值会因为不在 Stack 里而报错。
      //
      // 居中提示同挂这里：格子工具条上的弹幕开关、静音/音量颗都会往
      // `showGestureTip` 写文案，没有这块浮层就只剩一次状态置位和空转的计时器。
      controls: (state) => Stack(
        children: [
          buildDanmuView(state, tile),
          Obx(
            () => Offstage(
              offstage: !tile.showGestureTip.value,
              child: Center(child: buildPlayerCenterTip(tile, compact: true)),
            ),
          ),
        ],
      ),
      aspectRatio: fit.aspectRatio,
      fit: fit.fit,
      // 常亮由每一路各自的 ScreenAwakeService 持有计数，四路各开一次没有意义
      wakelock: false,
    );
  }

  /// 加载 / 未开播 / 加载失败三态，外加起播与卡顿时的缓冲。
  ///
  /// 与单画面同一套表达（`live_room_page.dart` 的 `buildMediaPlayer` +
  /// `player_controls.dart` 的 `PlayerLoadingOverlay`）：详情未到与流在缓冲都画
  /// 「压暗 + M3E 变形图形」，谁的流在等就只压暗谁那一格。不走
  /// `SmartDialog.showLoading`（全局单例浮层，四路会互相顶掉、还会盖住棋盘）。
  Widget _buildStates() {
    return Obx(() {
      if (tile.loadError.value) {
        return _buildCenterLabel("加载失败", tile.errorMessage);
      }
      if (tile.detail.value == null) {
        return const PlayerLoadingOverlay(size: 32);
      }
      if (!tile.liveStatus.value) {
        return _buildCenterLabel("未开播", null);
      }
      return buildPlaybackOverlay(tile, size: 32);
    });
  }

  Widget _buildCenterLabel(String text, String? detail) {
    return Center(
      child: Padding(
        padding: AppStyle.edgeInsetsA8,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              style: const TextStyle(fontSize: 12, color: AppPalette.white),
            ),
            if (detail != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, color: AppPalette.white54),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
