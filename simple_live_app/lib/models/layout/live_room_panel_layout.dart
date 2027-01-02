/// 直播间弹出面板的容器决策（右侧面板 / 底部抽屉）。
///
/// 纯算术、无 IO、无平台依赖（与 `sidebar_layout.dart`、`multi_play_layout.dart` 同一分层）：
/// 只按视口几何回答「面板该从右侧滑出还是从底部升起、该多宽/多高」，
/// 目标是尽量不遮挡播放画面。
library;

import 'dart:math' as math;
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart' show immutable;
import 'package:simple_live_app/models/layout/multi_play_layout.dart';
import 'package:simple_live_app/models/layout/sidebar_layout.dart';

/// 直播间右侧面板默认宽度（全屏或侧栏收起时使用，所有二级面板统一口径）。
const double kDefaultLiveRoomRightPanelWidth = 360;

/// 右侧面板（含右侧安全区）最多占视口宽度的比例。
const double kRightPanelMaxViewportFraction = 0.50;

/// 窄窗下右侧面板内容的最小可读宽度。
const double kRightPanelMinContentWidth = 260;

/// 贴合聊天侧栏时内容宽度的下限。
const double kRightPanelSidebarMinWidth = 280;

/// 竖屏窗口化时底部抽屉高度的下限。
const double kMinLiveRoomBottomSheetHeight = 220;

/// 横屏（宽 > 高）走右侧面板，竖屏回退底部抽屉。
bool usesRightPanelForViewport(Size viewportSize) => viewportSize.width > viewportSize.height;

/// 右侧面板总宽（含右侧安全区 [rightInset]）。
double resolveRightPanelWidth({
  required double preferredWidth,
  required double viewportWidth,
  double rightInset = 0,
  double? matchWidth,
  double maxViewportFraction = kRightPanelMaxViewportFraction,
  double minContentWidth = kRightPanelMinContentWidth,
}) {
  final safeInset = math.max(0.0, rightInset);
  if (viewportWidth <= 0) {
    return preferredWidth + safeInset;
  }
  if (matchWidth != null) {
    // 侧栏展开时严格贴合侧栏宽度：既不侵入左侧视频画面，也不比侧栏窄而露出聊天区边缘。
    final content = math.max(matchWidth, kRightPanelSidebarMinWidth);
    return math.min(viewportWidth, content + safeInset);
  }
  final desiredTotal = preferredWidth + safeInset;
  final maxByRatio = viewportWidth * maxViewportFraction;
  final minTotal = minContentWidth + safeInset;
  final total = desiredTotal <= maxByRatio ? desiredTotal : math.max(maxByRatio, minTotal);
  return math.min(total, viewportWidth);
}

@immutable
class LiveRoomPanelLayout {
  const LiveRoomPanelLayout({
    required this.useRightPanel,
    this.rightPanelMatchWidth,
    this.bottomSheetMaxHeight,
  });

  final bool useRightPanel;

  /// 横屏窗口化且聊天侧栏展开时，右侧面板应收在侧栏宽度内。
  final double? rightPanelMatchWidth;

  /// 竖屏窗口化时底部抽屉的最大高度（不越过上方视频下沿）。
  final double? bottomSheetMaxHeight;
}

/// 顶部导航栏默认高度（替代原 Material `kToolbarHeight`）。
const double _kDefaultToolbarHeight = 56.0;

LiveRoomPanelLayout resolveLiveRoomPanelLayout({
  required Size viewportSize,
  double topPadding = 0,
  bool fullScreen = false,
  bool sidebarVisible = false,
  double desiredSidebarWidth = kMultiPlayChromeWidth,
  int multiPlayRows = 1,
}) {
  if (usesRightPanelForViewport(viewportSize)) {
    final matchWidth = (!fullScreen && sidebarVisible)
        ? resolveLiveRoomSidebarWidth(
            desired: desiredSidebarWidth,
            availableWidth: viewportSize.width,
          )
        : null;
    return LiveRoomPanelLayout(
      useRightPanel: true,
      rightPanelMatchWidth: matchWidth,
    );
  }
  if (fullScreen) {
    return const LiveRoomPanelLayout(useRightPanel: false);
  }
  final videoHeight = multiPlayRows > 1
      ? (resolvePortraitVideoHeight(
            screenW: viewportSize.width,
            screenH: viewportSize.height,
            rows: multiPlayRows,
          ) ??
          viewportSize.width * 9 / 16)
      : viewportSize.width * 9 / 16;
  final safeHeight = math.max(
    0.0,
    viewportSize.height - math.max(0.0, topPadding),
  );
  final below = safeHeight - _kDefaultToolbarHeight - videoHeight;
  return LiveRoomPanelLayout(
    useRightPanel: false,
    bottomSheetMaxHeight: math.max(kMinLiveRoomBottomSheetHeight, below),
  );
}
