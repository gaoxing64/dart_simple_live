import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// 横向列表两端的滚动感知渐隐提示。
///
/// 仅在对应方向确实存在未展示的溢出内容（`extentBefore > 1` / `extentAfter > 1`）时
/// 才启用 `ShaderMask` 渐隐；桌面宽屏完整放下所有项或停在最左/最右端时完全跳过
/// `ShaderMask`，避免首项左缘或末项右缘出现突兀的暗化渐变。
class HorizontalEdgeFade extends StatefulWidget {
  const HorizontalEdgeFade({
    super.key,
    required this.child,
    this.fadeExtent = 16,
  });

  final Widget child;
  final double fadeExtent;

  @override
  State<HorizontalEdgeFade> createState() => _HorizontalEdgeFadeState();
}

class _HorizontalEdgeFadeState extends State<HorizontalEdgeFade> {
  final GlobalKey _childKey = GlobalKey(debugLabel: 'HorizontalEdgeFadeChild');
  bool _fadeLeft = false;
  bool _fadeRight = false;

  void _updateFromMetrics(ScrollMetrics metrics) {
    if (metrics.axis != Axis.horizontal) {
      return;
    }
    final nextLeft = metrics.extentBefore > 1.0;
    final nextRight = metrics.extentAfter > 1.0;
    if (nextLeft == _fadeLeft && nextRight == _fadeRight) {
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _fadeLeft = nextLeft;
      _fadeRight = nextRight;
    });
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.depth == 0) {
      _updateFromMetrics(notification.metrics);
    }
    return false;
  }

  bool _onMetricsNotification(ScrollMetricsNotification notification) {
    if (notification.depth == 0) {
      _updateFromMetrics(notification.metrics);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final child = KeyedSubtree(key: _childKey, child: widget.child);
    final Widget content;
    if (!_fadeLeft && !_fadeRight) {
      content = child;
    } else {
      final fadeLeft = _fadeLeft;
      final fadeRight = _fadeRight;
      final fadeExtent = widget.fadeExtent;
      content = ShaderMask(
        shaderCallback: (Rect bounds) {
          final double end = (fadeExtent / math.max(1, bounds.width)).clamp(0.0, 0.35);
          return LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              fadeLeft ? const Color(0x00FFFFFF) : const Color(0xFFFFFFFF),
              const Color(0xFFFFFFFF),
              const Color(0xFFFFFFFF),
              fadeRight ? const Color(0x00FFFFFF) : const Color(0xFFFFFFFF),
            ],
            stops: [0.0, end, 1 - end, 1.0],
          ).createShader(bounds);
        },
        blendMode: BlendMode.dstIn,
        child: child,
      );
    }
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: _onMetricsNotification,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScrollNotification,
        child: content,
      ),
    );
  }
}
