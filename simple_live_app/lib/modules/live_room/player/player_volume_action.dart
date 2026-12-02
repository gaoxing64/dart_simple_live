import 'dart:async';

import 'package:flutter/gestures.dart' show PointerScrollEvent, PointerSignalEvent;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_tooltip.dart';
import 'package:simple_live_app/models/shortcut_binding.dart';

/// 音量按钮此刻绑的是哪个量。
///
/// 绑的量按宿主不同是刻意决定（spec §3）：单播放的滑条必须是**总音量**
/// （那是 OSD 里唯一的总音量入口，换成按路系数就等于把它藏了），格子绑**该格系数**。
/// 两者共用同一个浮层形态，面板上不再标「总音量／第 N 路」——它正锚在这一路的按钮
/// 头上，上下文由位置给（作者 2026-10-04：面板里只放滑条）。
class VolumeTarget {
  VolumeTarget.master(LiveRoomController page)
      : _page = page,
        _tile = null;

  VolumeTarget.tile(LiveRoomController tile)
      : _page = null,
        _tile = tile;

  final LiveRoomController? _page;
  final LiveRoomController? _tile;

  /// 是否绑总音量（true＝单播放宿主，false＝格子宿主）。
  bool get isMaster => _tile == null;

  /// 这一路／这一页的 controller：静音与「总音量变更后重算各路」都归它。
  LiveRoomController get _owner => _tile ?? _page!;

  /// 换算给显示与滚轮步进的音量比值（tile 本来就是 0~1 的系数，master 是
  /// `playerVolume / playerMaxVolume`——上限被调低过又留着更大的音量时它会 >1，
  /// 只在显示侧夹住，这里不替设置再夹一遍）。
  double get ratio {
    if (isMaster) {
      final settings = AppSettingsController.instance;
      // playerMaxVolume 是 Rx<int>（mpv 的 volume-max）：这里只做归一化，
      // 上限的夹取仍然只在设置侧那一条路径上。
      final max = settings.playerMaxVolume.value.toDouble();
      return max <= 0 ? 0 : settings.playerVolume.value / max;
    }
    return _tile!.volumeFactor.value;
  }

  /// 图标回答的是「这一路现在听得到吗」：绑定的那个量在 0。
  ///
  /// 静音没有自己的状态位——master 看总音量 `playerVolume`，tile 看本路系数
  /// （即 [ratio]），与滑条、滚轮、快捷键写的是**同一个量**。所以静音后拖滑条
  /// 本身就是一次音量写入，拖回 >0 即自然解除静音，图标、滑条与实际出声
  /// 三者永远一致。
  bool get muted => ratio <= 0.001;

  /// 滑条/滚轮的显示读数（百分比）。
  ///
  /// master 显示**实际总音量**（0~volume-max）：上限设成 130 时读数最高就是
  /// 130%，而不是把量程归一化回「100%」——归一化读数会让用户分不清当前是原
  /// 音量还是已经放大。tile 显示本路系数的百分比。
  int get percent => isMaster ? AppSettingsController.instance.playerVolume.value.round() : (ratio * 100).round();

  /// 把滑条位置 [ratio] 换算成显示读数。
  ///
  /// 拖动/滚轮在**写之前**先算读数做去重：读数没跨过一个整数百分比就不落盘，
  /// 与改造前的行为一致。
  int percentAt(double ratio) {
    final clamped = ratio.clamp(0.0, 1.0);
    if (isMaster) {
      return (clamped * AppSettingsController.instance.playerMaxVolume.value).round();
    }
    return (clamped * 100).round();
  }

  void setValueRatio(double ratio) {
    final clamped = ratio.clamp(0.0, 1.0);
    if (isMaster) {
      final settings = AppSettingsController.instance;
      // 先转 double 再乘：int×double 的静态类型是 num，喂不进 setPlayerVolume。
      final max = settings.playerMaxVolume.value.toDouble();
      settings.setPlayerVolume(max * clamped);
      // 总音量是唯一的音量权威：压低开启时非聚焦格按 ratio 跟着走
      _owner.multiPlay.applyVolumes();
      return;
    }
    // 唯一的夹取路径是 nudgeVolumeFactor：这里把绝对值换算成增量交给它，
    // 顺带由它维护「静音前的系数」，取消静音才能还原到拖过的值。
    _tile!.nudgeVolumeFactor(clamped - _tile!.volumeFactor.value);
  }

  void nudge(double deltaRatio) => setValueRatio(ratio + deltaRatio);

  /// 点一下静音／取消静音：写的就是绑定的那个量。
  ///
  /// 静音＝把它拖到 0（master 写总音量、tile 写本路系数），取消静音＝还原到
  /// 静音前的值。没有第二套静音权威，所以「静音状态下拖滑条」就是一次正常的
  /// 音量写入：拖回 >0 即自然解除静音，不会出现「读数变了、声音还是 0」。
  /// 提示走 [_owner.showCenterTip]：点音量颗、`⋮` 里的静音行与快捷键 `M`
  /// 三条入口共用同一块居中浮层，和播放器的其它开关反馈一致。
  void toggleMute() {
    if (isMaster) {
      final settings = AppSettingsController.instance;
      if (muted) {
        // 还原静音前的总音量；记忆值本身也在静音侧时退回上限（见该方法注释）。
        settings.restorePlayerVolumeFromMute();
      } else {
        settings.setPlayerVolume(0);
      }
      // 总音量是唯一的音量权威：多开时各路按新总音量重算
      _owner.multiPlay.applyVolumes();
    } else {
      // 格子宿主：本路系数的 0 ⇄ 静音前系数，与 `muteTile` 同一个权威。
      _owner.toggleMute();
    }
    _owner.showCenterTip(muted ? "已静音" : "取消静音");
  }
}

/// 音量按钮的两态：点击＝静音这一路，悬停＝出滑条浮层。
///
/// 画面上另有一套粗犷入口——滚轮与竖向拖拽（见 `PlayerMouseGestureLayer`），
/// 不必把指针精确停在 icon 上。滚轮入口按宿主分工：单播放宿主的画面层已经
/// 接了滚轮（调总音量），这颗按钮上不再接，免得两层入口在同一个画面上打架；
/// 多开格子没有挂手势层，滚轮留在按钮上，调的是这一路的系数（与滑条同一个量）。
/// 悬停弹出滑条本身不受影响。触屏没有 hover，点击改为弹滑条（[isTouch]）。
///
/// 点击静音要保住：原先格子上「点一下静音」是快按，滑条做成悬停弹出之后仍然不改它，
/// 否则「静音这路」从一次点击变成两次操作。
///
/// **浮层形态**（作者 2026-10-04 定）：滑条浮在按钮**正上方居中**，样式回到改造前那条
/// `showVolumeSlider`——`Theme.cardColor` 圆角 12 的面板 + 默认 Material `Slider`（宽 200）。
/// 面板里只放滑条（连「总音量／第 N 路」那行标题也去掉：面板就锚在这一路的按钮正上方，
/// 上下文由锚点给）。
///
/// WHY 浮层必须挂进 `Overlay`，而不是在按钮外面套一层
/// `Stack(clipBehavior: Clip.none)` + `Positioned`（下一个读到这里的人一定会想再试
/// 一次 Positioned）：命中测试是逐层按**盒子自己的尺寸**把关的 —— `RenderBox.hitTest`
/// 先要求 `size.contains(position)` 才进孩子；`Positioned` 孩子不参与 `RenderStack` 的
/// 尺寸（那层 Stack 的盒子就只有按钮那么大），`RenderStack` 又只覆写了 `hitTestChildren`、
/// 没覆写 `hitTest`，而 `clipBehavior: Clip.none` 只影响绘制。结果浮在按钮盒外的滑条
/// 画得出来、指针进不去：移过去就掉出按钮的 `MouseRegion`（`onExit` → 当场收起），
/// 点它还会穿到下层。
///
/// 同一套 `Positioned` 挂到 `Overlay` 上就同时画得出、点得动：Overlay 的
/// `_RenderTheater` 盒子铺满整屏，`Positioned` 的孩子既落在它的命中区域里、又按自身
/// 内容定尺寸（Overlay 发给 overlay 孩子的是铺满整屏的紧约束，只有 `Positioned` 会把
/// 松约束传给孩子 —— 直接返回面板本体会被拉成整屏，底色与 `MouseRegion` 跟着盖住全屏）。
/// 这正是 Flutter 自己 `Tooltip` 的做法，这里用
/// `OverlayPortal.overlayChildLayoutBuilder` 拿锚点在 Overlay 里的位置。
///
/// 指针从按钮走到浮层要穿过两者之间那段空隙（两个 `MouseRegion` 都不命中），
/// 所以收起走 [_hideGrace] 宽限：离开按钮先计时，落进浮层就取消。
///
/// 触屏没有 `onEnter`，滑条只能靠点击开合，停留时间由 [_touchLinger] 给。
class VolumeActionWidget extends StatefulWidget {
  const VolumeActionWidget({
    super.key,
    required this.target,
    required this.style,
    this.iconSize = 24,
    this.isTouch = false,
    this.onInteract,
  });

  final VolumeTarget target;
  final ButtonStyle style;
  final double iconSize;
  final VoidCallback? onInteract;

  /// 面板宽度＝滑条宽 + 左右内边距。定位要夹取水平位置，得先知道自己是多宽。
  static const double _sliderWidth = 200;
  static const double _panelPadding = 4;
  static const double _panelWidth = _sliderWidth + _panelPadding * 2;

  /// 浮层与按钮之间的空隙，靠 [_hideGrace] 跨过去。
  static const double _popoverGap = 6;

  /// 收起宽限：只要够指针跨过按钮盒与浮层之间那 6px 就行，不该做成可感知的延迟。
  static const Duration _hideGrace = Duration(milliseconds: 150);

  /// 触屏上浮层停留多久后自动收起（没有 hover 可以依赖，也没有点外部就关的遮罩）。
  /// 每次拖动滑条都会重新计时，所以「拖到一半被收掉」不会发生。
  static const Duration _touchLinger = Duration(milliseconds: 2500);

  /// 滚轮一格改的系数（与改造前那版一致）。
  static const double _wheelStep = 0.05;

  /// true＝触屏（没有 hover）：点击这颗按钮开/关浮层，**不再**是静音。
  /// 静音在触屏上另有入口——`⋮` 里那行 `muteTile`（见 `player_actions.dart` 的
  /// [PlayerActionId.muteTile]）。
  final bool isTouch;

  @override
  State<VolumeActionWidget> createState() => _VolumeActionWidgetState();
}

class _VolumeActionWidgetState extends State<VolumeActionWidget> {
  /// 浮层的开关（内容见 `_buildPopover`）。
  final OverlayPortalController _popover = OverlayPortalController();

  /// 指针停在按钮上。
  bool _hovering = false;

  /// 指针停在浮层里（滑条能被拖住就靠它）。
  bool _popoverHovered = false;

  bool _showingTip = false;
  Timer? _tipTimer;
  Timer? _hideTimer;

  /// 触屏上浮层的停留计时（[_touchLinger]）。桌面恒为 null。
  Timer? _touchTimer;

  @override
  void dispose() {
    _tipTimer?.cancel();
    _hideTimer?.cancel();
    _touchTimer?.cancel();
    // 浮层是 `OverlayPortal` 的孩子，随本 widget 一起卸载，不必（也不该在 dispose 里）
    // 再调 `_popover.hide()`——那时控制器的 attach 目标已经没了。
    super.dispose();
  }

  void _onButtonEnter() {
    _hideTimer?.cancel();
    setState(() => _hovering = true);
    _syncPopover();
  }

  void _onButtonExit() {
    _scheduleHide();
  }

  /// 浮层自己的 `MouseRegion`：指针落进来就把收起计时取消掉。
  void _onPopoverEnter() {
    _hideTimer?.cancel();
    setState(() => _popoverHovered = true);
    _syncPopover();
  }

  /// 离开按钮**或**离开浮层都走这里，而不是直接收起：两处之间那段空隙里两个
  /// `MouseRegion` 都不命中，立刻收就等于「鼠标永远追不上滑条」。
  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(VolumeActionWidget._hideGrace, _hide);
  }

  void _hide() {
    _hideTimer?.cancel();
    _touchTimer?.cancel();
    if (!mounted) {
      return;
    }
    setState(() {
      _hovering = false;
      _popoverHovered = false;
    });
    _syncPopover();
  }

  /// 触屏：点一下开浮层、再点一下关。没有 hover 可依赖，停留时间只能由计时器给；
  /// 每次拖动滑条都会重新计时（见 `_buildSlider` 的 onChanged），不会拖到一半被收掉。
  void _toggleByTouch() {
    if (_popover.isShowing) {
      _hide();
      return;
    }
    setState(() => _hovering = true);
    _syncPopover();
    _restartTouchLinger();
  }

  void _restartTouchLinger() {
    _touchTimer?.cancel();
    _touchTimer = Timer(VolumeActionWidget._touchLinger, _hide);
  }

  /// 可见性由两块区域共同决定：指针在按钮上、或在浮层里，两边都离开才收起。
  void _syncPopover() {
    if (_hovering || _popoverHovered) {
      if (!_popover.isShowing) {
        _popover.show();
      }
    } else if (_popover.isShowing) {
      _popover.hide();
    }
  }

  void _showTip() {
    _tipTimer?.cancel();
    if (!_showingTip) {
      setState(() => _showingTip = true);
    }
    _tipTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) {
        setState(() => _showingTip = false);
      }
    });
  }

  /// 滚轮：只给格子宿主（单播放宿主的滚轮归画面手势层，调的是总音量，
  /// 与这颗按钮绑的量不同，不能让它在这里再改一遍）。
  ///
  /// 比值滚到边界后直接返回：`nudge` 后面是 `setValueRatio` → 落盘，
  /// 在 0%/100% 上继续滚不该反复写设置、也不该反复闪读数。
  void _onPointerSignal(PointerSignalEvent event) {
    final target = widget.target;
    if (target.isMaster || event is! PointerScrollEvent) {
      return;
    }
    final before = target.ratio;
    target.nudge(event.scrollDelta.dy > 0 ? -VolumeActionWidget._wheelStep : VolumeActionWidget._wheelStep);
    if (target.ratio == before) {
      return;
    }
    widget.onInteract?.call();
    _showTip();
  }

  /// 默认 Material `Slider`：改造前那条 `showVolumeSlider` 就是这个形态。
  /// 别再套自定义 `SliderTheme`（细白轨 + `RoundedRectSliderTrackShape` 是上一版的样子，
  /// 作者判「不像 Material Design」），深浅主题跟着 `cardColor` 一起走。
  Widget _buildSlider() {
    return Obx(() {
      // 只夹**显示**用的比值，不引入第二条音量权威：存储里可能留着比后来调低的
      // `playerMaxVolume` 更大的值（只有 `setPlayerMaxVolume` 会夹一次，读盘时不夹），
      // 而 `Slider(value:)` 断言 `value <= max`，越界就直接崩。写回去仍然是原值。
      final ratio = widget.target.ratio.clamp(0.0, 1.0);
      return SizedBox(
        width: VolumeActionWidget._sliderWidth,
        child: Slider(
          value: ratio,
          onChanged: (value) {
            widget.onInteract?.call();
            widget.target.setValueRatio(value);
            // 拖动时浮一下读数：眼睛盯着滑条的时候，最需要读数确认拖到了哪儿。
            // 每次拖动都重新计时，持续拖动期间读数会一直挂着。
            _showTip();
            if (widget.isTouch) {
              _restartTouchLinger();
            }
          },
        ),
      );
    });
  }

  /// 拖动滑条时在面板里浮一下百分比：眼睛盯着滑条时，有个读数才知道这次改到了哪儿。
  /// 颜色交给面板的 `Material`（`cardColor` 上不能用死白色，浅色主题会直接看不见）。
  ///
  /// 读数取 [VolumeTarget.percent]（master＝实际总音量），不是滑条位置 ×100：
  /// 上限设到 130 时，滑条右端必须显示 130%，否则用户无从判断当前是不是放大态。
  Widget _buildTip() {
    return IgnorePointer(
      child: Obx(
        () => Text(
          "${widget.target.percent}%",
          style: const TextStyle(fontSize: 12),
        ),
      ),
    );
  }

  /// 浮层本体：由 `OverlayPortal` 构建在 `Overlay` 里，跟着按钮定位，
  /// 并且**自带** `MouseRegion`（指针落进来就不收起）。
  ///
  /// 它是本 widget 元素树里的孩子（只是被渲染到 Overlay 上），所以读得到宿主状态
  /// （`_showingTip`），宿主 `setState` 会直接带它重建。
  Widget _buildPopover(BuildContext context, OverlayChildLayoutInfo info) {
    // 按钮的**上边中点**，换算到 Overlay 的坐标系（OverlayPortal 每帧布局时重算，
    // 所以胶囊/条带移位时浮层会跟着走）。取中点不是右上角：改造前那条
    // `SmartDialog.showAttach` 用的就是 `Alignment.topCenter`，浮层正压在 icon 头上；
    // 上一版锚在右上角再向左展开，作者手测判的就是这个「多开时浮层偏了」。
    final anchor = MatrixUtils.transformPoint(
      info.childPaintTransform,
      Offset(info.childSize.width / 2, 0),
    );
    // 夹在 Overlay 内：贴窗口左右边的格子（多开 2×2 里最左／最右那两格）不能让
    // 208 宽的面板被裁掉一半。
    const gap = VolumeActionWidget._popoverGap;
    final panelWidth = VolumeActionWidget._panelWidth;
    final left = (anchor.dx - panelWidth / 2).clamp(
      4.0,
      (info.overlaySize.width - panelWidth - 4.0).clamp(4.0, double.infinity),
    );
    final bottom = info.overlaySize.height - anchor.dy + gap;
    return Positioned(
      left: left,
      bottom: bottom,
      child: MouseRegion(
        onEnter: (_) => _onPopoverEnter(),
        onExit: (_) => _scheduleHide(),
        child: Material(
          // 与改造前 `showVolumeSlider` 同一份底：cardColor + 圆角 12 + 内边距 4。
          color: Theme.of(context).cardColor,
          borderRadius: AppStyle.radius12,
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(VolumeActionWidget._panelPadding),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // 读数也放进面板里：它若还留在按钮那一层的 `Positioned`，
                // 会被这块 Overlay 面板盖住，滚轮调完看不见数值。
                if (_showingTip) _buildTip(),
                _buildSlider(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final control = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => _onButtonEnter(),
      onExit: (_) => _onButtonExit(),
      // 滚轮由外层 `Listener` 按宿主分派（见 [_onPointerSignal]）：格子调这一路，
      // 单播放宿主不接（画面层统一调总音量）。这里只留点击（静音）与悬停（滑条）。
      child: Obx(() {
        final muted = widget.target.muted;
        return shortcutTooltip(
          label: widget.isTouch
              ? "音量"
              : muted
                  ? "取消静音"
                  : "静音",
          // 触屏点音量颗是弹滑条、不是静音（静音在 ⋮ 的 muteTile），
          // 所以只有非触屏才挂 M 键帽，否则提示的是「点它并不会做」的动作。
          shortcut: widget.isTouch ? null : PlayerShortcut.mute,
          child: IconButton(
            tooltip: null,
            style: widget.style,
            iconSize: widget.iconSize,
            icon: Icon(muted ? Icons.volume_off : Icons.volume_up),
            onPressed: () {
              widget.onInteract?.call();
              if (widget.isTouch) {
                _toggleByTouch();
                return;
              }
              widget.target.toggleMute();
            },
          ),
        );
      }),
    );
    // 锚点就是这个按钮区域本身：`overlayChildLayoutBuilder` 在每次布局时把它的
    // 位置与尺寸交给 `_buildPopover`，浮层因此能跟着窗口缩放/胶囊移位。
    // 滚轮监听包在锚点上（只有指针停在这颗按钮上才收得到）。
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _popover,
      overlayChildBuilder: _buildPopover,
      child: Listener(
        onPointerSignal: _onPointerSignal,
        child: control,
      ),
    );
  }
}
