import 'package:flutter/widgets.dart';

/// 无顶栏滚动页的顶部渐隐遮罩：让滚入状态栏区域的内容柔和消隐，避免与系统时钟/电量硬碰撞。
///
/// 仅在存在顶部系统安全区（如移动端状态栏）时启用 `ShaderMask`，桌面端零额外开销。
class TopProgressiveFade extends StatelessWidget {
  const TopProgressiveFade({
    required this.child,
    this.extraFade = 12,
    super.key,
  });

  final Widget child;
  final double extraFade;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    if (topInset <= 0) {
      return child;
    }
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        if (bounds.height <= 0) {
          return const LinearGradient(colors: [Color(0xFFFFFFFF), Color(0xFFFFFFFF)]).createShader(bounds);
        }
        final fadeEnd = ((topInset + extraFade) / bounds.height).clamp(0.0, 0.25);
        final clearStart = (topInset * 0.45 / bounds.height).clamp(0.0, fadeEnd);
        return LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [
            Color(0x00000000),
            Color(0x00000000),
            Color(0xFFFFFFFF),
            Color(0xFFFFFFFF),
          ],
          stops: [0.0, clearStart, fadeEnd, 1.0],
        ).createShader(bounds);
      },
      child: child,
    );
  }
}
