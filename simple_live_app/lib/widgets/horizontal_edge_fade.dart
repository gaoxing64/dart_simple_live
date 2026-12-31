import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// 横向列表两端的渐隐提示。
class HorizontalEdgeFade extends StatelessWidget {
  const HorizontalEdgeFade({
    super.key,
    required this.child,
    this.fadeExtent = 16,
  });

  final Widget child;
  final double fadeExtent;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (Rect bounds) {
        final double end = (fadeExtent / math.max(1, bounds.width)).clamp(0.0, 0.35);
        return LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: const [
            Color(0x00FFFFFF),
            Color(0xFFFFFFFF),
            Color(0xFFFFFFFF),
            Color(0x00FFFFFF),
          ],
          stops: [0.0, end, 1 - end, 1.0],
        ).createShader(bounds);
      },
      blendMode: BlendMode.dstIn,
      child: child,
    );
  }
}
