/// 播放器 OSC 专用高清矢量图标集（基于 `prism_ui` 原生 GPU 抗锯齿 `Glyph` / `GlyphIcon`）。
///
/// 彻底替换原本的 200×200 缩小锯齿位图 PNG（`icon_danmaku_*.png`）与在 Windows
/// 低 DPI 下易出现微调偏移/细线锯齿的 TTF 字体图标，统一使用 `24×24` 光学网格与
/// 圆端圆角描边，任意缩放倍率下保持锐利一致。
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';

abstract final class PlayerGlyphs {
  /// 实心圆角播放三角（配合 `fill: 1` 使用）。
  static const play = Glyph([
    GlyphPolyline(
      [
        GlyphVertex(7.5, 5.2, 1.8),
        GlyphVertex(19.0, 12.0, 1.8),
        GlyphVertex(7.5, 18.8, 1.8),
      ],
      closed: true,
    ),
  ]);

  /// 实心圆角双竖暂停条（配合 `fill: 1` 使用）。
  static const pause = Glyph([
    GlyphBox(6.2, 5.0, 10.2, 19.0, 1.5),
    GlyphBox(13.8, 5.0, 17.8, 19.0, 1.5),
  ]);

  /// 圆形刷新箭头弧。
  static const refresh = Glyph([
    GlyphArc(12, 12, 7.2, -math.pi * 0.15, math.pi * 1.62, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(18.6, 5.0),
      GlyphVertex(18.6, 9.2),
      GlyphVertex(14.4, 9.2),
    ], role: GlyphRole.line),
  ]);

  /// 弹幕设置：圆角气泡 + 顶部弹幕横线 + 底部滑动调节指示点。
  static const danmakuSettings = Glyph([
    GlyphBox(3.5, 4.5, 20.5, 17.5, 3.2),
    GlyphPath('M 7.5 9.2 H 16.5', role: GlyphRole.line),
    GlyphPath('M 7.5 13.0 H 11.2', role: GlyphRole.line),
    GlyphPath('M 15.2 13.0 H 16.5', role: GlyphRole.line),
    GlyphCircle(13.2, 13.0, 1.4, role: GlyphRole.line, solid: true),
  ]);

  /// 开启弹幕：圆角气泡 + 双行流畅弹幕横线。
  static const danmakuOn = Glyph([
    GlyphBox(3.5, 4.5, 20.5, 17.5, 3.2),
    GlyphPath('M 7.5 9.2 H 15.5', role: GlyphRole.line),
    GlyphPath('M 9.0 13.0 H 16.5', role: GlyphRole.line),
  ]);

  /// 关闭弹幕：圆角气泡 + 利落斜杠。
  static const danmakuOff = Glyph([
    GlyphBox(3.5, 4.5, 20.5, 17.5, 3.2),
    GlyphPath('M 4.5 19.5 L 19.5 4.5', role: GlyphRole.line),
  ]);

  /// 截图：圆角相机机身 + 取景顶凸 + 镜头圆环。
  static const screenshot = Glyph([
    GlyphPolyline(
      [
        GlyphVertex(4.0, 8.2, 2.0),
        GlyphVertex(8.0, 8.2, 0.8),
        GlyphVertex(9.4, 5.5, 1.0),
        GlyphVertex(14.6, 5.5, 1.0),
        GlyphVertex(16.0, 8.2, 0.8),
        GlyphVertex(20.0, 8.2, 2.0),
        GlyphVertex(20.0, 18.5, 2.0),
        GlyphVertex(4.0, 18.5, 2.0),
      ],
      closed: true,
    ),
    GlyphCircle(12.0, 13.2, 3.1, role: GlyphRole.line),
  ]);

  /// 录制：外环 + 中心实心圆点。
  static const record = Glyph([
    GlyphCircle(12.0, 12.0, 7.6, role: GlyphRole.line),
    GlyphCircle(12.0, 12.0, 3.1, role: GlyphRole.line, solid: true),
  ]);

  /// 录制中停止：外环 + 中心圆角小方块。
  static const stopRecord = Glyph([
    GlyphCircle(12.0, 12.0, 7.6, role: GlyphRole.line),
    GlyphBox(9.3, 9.3, 14.7, 14.7, 1.2, role: GlyphRole.line),
  ]);

  /// 音量开启：扬声器锥体 + 双声波弧。
  static const volumeUp = Glyph([
    GlyphPolyline(
      [
        GlyphVertex(4.2, 9.4, 1.0),
        GlyphVertex(7.6, 9.4, 0.4),
        GlyphVertex(11.8, 5.8, 1.0),
        GlyphVertex(11.8, 18.2, 1.0),
        GlyphVertex(7.6, 14.6, 0.4),
        GlyphVertex(4.2, 14.6, 1.0),
      ],
      closed: true,
    ),
    GlyphArc(12.0, 12.0, 4.2, -0.78, 1.56, role: GlyphRole.line),
    GlyphArc(12.0, 12.0, 7.8, -0.72, 1.44, role: GlyphRole.line),
  ]);

  /// 静音：扬声器锥体 + 右侧利落交叉。
  static const volumeOff = Glyph([
    GlyphPolyline(
      [
        GlyphVertex(4.2, 9.4, 1.0),
        GlyphVertex(7.6, 9.4, 0.4),
        GlyphVertex(11.8, 5.8, 1.0),
        GlyphVertex(11.8, 18.2, 1.0),
        GlyphVertex(7.6, 14.6, 0.4),
        GlyphVertex(4.2, 14.6, 1.0),
      ],
      closed: true,
    ),
    GlyphPath('M 15.6 9.6 L 20.4 14.4 M 20.4 9.6 L 15.6 14.4', role: GlyphRole.line),
  ]);

  /// 小窗 / 画中画：外框 + 右下角小窗。
  static const smallWindow = Glyph([
    GlyphBox(3.5, 5.5, 20.5, 18.5, 2.4),
    GlyphBox(12.2, 12.0, 17.6, 15.6, 1.0, role: GlyphRole.line),
  ]);

  /// 全屏：四角圆端外扩括弧。
  static const fullscreen = Glyph([
    GlyphPath(
      'M 5.2 9.4 V 6.6 Q 5.2 5.2 6.6 5.2 H 9.4 '
      'M 14.6 5.2 H 17.4 Q 18.8 5.2 18.8 6.6 V 9.4 '
      'M 18.8 14.6 V 17.4 Q 18.8 18.8 17.4 18.8 H 14.6 '
      'M 9.4 18.8 H 6.6 Q 5.2 18.8 5.2 17.4 V 14.6',
      role: GlyphRole.line,
    ),
  ]);

  /// 退出全屏：四角圆端内收括弧。
  static const fullscreenExit = Glyph([
    GlyphPath(
      'M 9.6 5.2 V 8.2 Q 9.6 9.6 8.2 9.6 H 5.2 '
      'M 18.8 9.6 H 15.8 Q 14.4 9.6 14.4 8.2 V 5.2 '
      'M 14.4 18.8 V 15.8 Q 14.4 14.4 15.8 14.4 H 18.8 '
      'M 5.2 14.4 H 8.2 Q 9.6 14.4 9.6 15.8 V 18.8',
      role: GlyphRole.line,
    ),
  ]);

  /// 画面尺寸：圆角画框 + 对角伸缩折角。
  static const scale = Glyph([
    GlyphBox(3.5, 5.5, 20.5, 18.5, 2.4),
    GlyphPath('M 7.5 11.8 V 9.2 H 10.2 M 16.5 12.2 V 14.8 H 13.8', role: GlyphRole.line),
  ]);

  /// 换台列表：三条横线 + 左侧播放小三角。
  static const pick = Glyph([
    GlyphPath('M 4.8 7.5 H 19.2 M 4.8 12.0 H 13.2 M 4.8 16.5 H 13.2', role: GlyphRole.line),
    GlyphPolyline(
      [
        GlyphVertex(16.0, 11.2, 0.5),
        GlyphVertex(19.8, 14.0, 0.5),
        GlyphVertex(16.0, 16.8, 0.5),
      ],
      closed: true,
      role: GlyphRole.line,
    ),
  ]);

  /// 锁定：圆角锁体 + 闭合锁梁。
  static const lock = Glyph([
    GlyphBox(5.5, 10.8, 18.5, 19.5, 2.2),
    GlyphArc(12.0, 8.8, 3.6, math.pi, math.pi, role: GlyphRole.line),
    GlyphPath('M 8.4 8.8 V 10.8 M 15.6 8.8 V 10.8', role: GlyphRole.line),
  ]);

  /// 解锁：圆角锁体 + 左侧开口锁梁。
  static const lockOpen = Glyph([
    GlyphBox(5.5, 10.8, 18.5, 19.5, 2.2),
    GlyphArc(12.0, 8.8, 3.6, math.pi, math.pi, role: GlyphRole.line),
    GlyphPath('M 15.6 8.8 V 10.8', role: GlyphRole.line),
  ]);

  /// 清晰度：圆角 HD 框。
  static const quality = Glyph([
    GlyphBox(3.5, 6.0, 20.5, 18.0, 2.6),
    GlyphPath(
        'M 7.5 9.2 V 14.8 M 11.0 9.2 V 14.8 M 7.5 12.0 H 11.0 M 14.0 9.2 V 14.8 M 14.0 9.2 H 15.6 Q 17.5 9.2 17.5 12.0 Q 17.5 14.8 15.6 14.8 H 14.0',
        role: GlyphRole.line),
  ]);

  /// 定时关闭：时钟圆环 + 指针。
  static const timer = Glyph([
    GlyphCircle(12.0, 12.6, 7.2, role: GlyphRole.line),
    GlyphPath('M 9.6 3.8 H 14.4 M 12.0 8.8 V 12.8 L 14.8 14.2', role: GlyphRole.line),
  ]);

  /// 播放信息：圆环 + 中心 i。
  static const info = Glyph([
    GlyphCircle(12.0, 12.0, 7.8, role: GlyphRole.line),
    GlyphPath('M 12.0 11.2 V 15.8', role: GlyphRole.line),
    GlyphCircle(12.0, 8.4, 0.9, role: GlyphRole.line, solid: true),
  ]);

  /// 分享：三个节点与连线。
  static const share = Glyph([
    GlyphCircle(17.2, 6.6, 2.1, role: GlyphRole.line),
    GlyphCircle(6.8, 12.0, 2.1, role: GlyphRole.line),
    GlyphCircle(17.2, 17.4, 2.1, role: GlyphRole.line),
    GlyphLink(Offset(6.8, 12.0), Offset(17.2, 6.6), 2.1),
    GlyphLink(Offset(6.8, 12.0), Offset(17.2, 17.4), 2.1),
  ]);

  /// 外部打开：圆角方框 + 右上箭头。
  static const openExternal = Glyph([
    GlyphPath('M 13.0 5.5 H 7.2 Q 5.2 5.5 5.2 7.5 V 16.8 Q 5.2 18.8 7.2 18.8 H 16.5 Q 18.5 18.8 18.5 16.8 V 11.0',
        role: GlyphRole.line),
    GlyphPath('M 14.5 5.5 H 18.5 V 9.5 M 18.2 5.8 L 11.6 12.4', role: GlyphRole.line),
  ]);

  /// 自定义布局：四格圆角方阵。
  static const layoutGrid = Glyph([
    GlyphBox(4.5, 4.5, 10.6, 10.6, 1.8),
    GlyphBox(13.4, 4.5, 19.5, 10.6, 1.8),
    GlyphBox(4.5, 13.4, 10.6, 19.5, 1.8),
    GlyphBox(13.4, 13.4, 19.5, 19.5, 1.8),
  ]);

  /// 回到直播快进箭头。
  static const fastForward = Glyph([
    GlyphPath('M 6.0 7.5 L 11.5 12.0 L 6.0 16.5 M 13.0 7.5 L 18.5 12.0 L 13.0 16.5', role: GlyphRole.line),
  ]);

  /// 切换线路 / 左右双向箭头。
  static const swapHoriz = Glyph([
    GlyphPath('M 5.5 9.0 H 18.5 L 15.2 5.8 M 18.5 15.0 H 5.5 L 8.8 18.2', role: GlyphRole.line),
  ]);

  /// 将播放器动作 id 映射为高清矢量 `Glyph`。
  static Glyph glyphForAction(PlayerActionId id) => switch (id) {
        PlayerActionId.playPause => play,
        PlayerActionId.refresh => refresh,
        PlayerActionId.danmakuToggle => danmakuOn,
        PlayerActionId.danmakuSettings => danmakuSettings,
        PlayerActionId.screenshot => screenshot,
        PlayerActionId.record => record,
        PlayerActionId.pick => pick,
        PlayerActionId.quality => quality,
        PlayerActionId.line => swapHoriz,
        PlayerActionId.scale => scale,
        PlayerActionId.smallWindow => smallWindow,
        PlayerActionId.fullscreenToggle => fullscreen,
        PlayerActionId.debugInfo => info,
        PlayerActionId.autoExit => timer,
        PlayerActionId.share => share,
        PlayerActionId.copyUrl => Glyphs.copy,
        PlayerActionId.openApp => openExternal,
        PlayerActionId.volume => volumeUp,
        PlayerActionId.muteTile => volumeOff,
        PlayerActionId.back => Glyphs.arrowBack,
        PlayerActionId.more => Glyphs.more,
        PlayerActionId.title => layoutGrid,
      };
}
