import 'dart:ui' show ImageFilter, clampDouble;

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

/// 参考 `prism_ui/lib/bar_item_presence.dart` (`_GlyphSwap`) 的图标切换过渡组件：
/// - 旧图标以弹性曲线缩小淡出，新图标从 `scale: 0.2 -> 1.0` 弹入；
/// - 液态玻璃开启且未禁用动效时叠加 `ImageFiltered(ImageFilter.blur)` 虚化变形，
///   动画静止后立即关闭 `enabled: false` 零常驻 GPU 开销；
/// - 纯色莫奈模式下跳过模糊，保留干脆的缩放淡入淡出。
class PrismGlassSwapIcon extends StatefulWidget {
  const PrismGlassSwapIcon({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 280),
    this.blurSigma = 7.0,
    this.minScale = 0.2,
  });

  final Widget child;
  final Duration duration;
  final double blurSigma;
  final double minScale;

  @override
  State<PrismGlassSwapIcon> createState() => _PrismGlassSwapIconState();
}

class _PrismGlassSwapIconState extends State<PrismGlassSwapIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: 1.0,
  )..addStatusListener(_handleStatus);

  late Widget _current = widget.child;
  Widget? _previous;

  @override
  void didUpdateWidget(covariant PrismGlassSwapIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.duration != oldWidget.duration) {
      _controller.duration = widget.duration;
    }
    if (!Widget.canUpdate(_current, widget.child)) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _previous = null;
        _current = widget.child;
        _controller.value = 1.0;
      } else {
        _previous = _current;
        _current = widget.child;
        _controller.forward(from: 0.0);
      }
    } else {
      _current = widget.child;
    }
  }

  void _handleStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _previous != null) {
      setState(() => _previous = null);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final blurs = LiquidGlassScope.of(context) && !MediaQuery.disableAnimationsOf(context);
    final previous = _previous;
    if (previous == null) {
      return _current;
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeOutCubic.transform(clampDouble(_controller.value, 0.0, 1.0));
        return Stack(
          alignment: Alignment.center,
          children: [
            _GlassSwapLayer(
              shown: 1.0 - t,
              blurs: blurs,
              blurSigma: widget.blurSigma,
              minScale: widget.minScale,
              child: previous,
            ),
            _GlassSwapLayer(
              shown: t,
              blurs: blurs,
              blurSigma: widget.blurSigma,
              minScale: widget.minScale,
              child: _current,
            ),
          ],
        );
      },
    );
  }
}

class _GlassSwapLayer extends StatelessWidget {
  const _GlassSwapLayer({
    required this.shown,
    required this.blurs,
    required this.blurSigma,
    required this.minScale,
    required this.child,
  });

  final double shown;
  final bool blurs;
  final double blurSigma;
  final double minScale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final clamped = clampDouble(shown, 0.0, 1.0);
    final sigma = blurs ? blurSigma * (1.0 - clamped) : 0.0;
    return Opacity(
      opacity: clamped,
      child: Transform.scale(
        scale: minScale + (1.0 - minScale) * clamped,
        child: ImageFiltered(
          enabled: sigma > 0.05,
          imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: child,
        ),
      ),
    );
  }
}

/// 并发模糊层计数器：防止大批量状态同时回包或高密度弹幕涌入时低端设备同帧创建过多模糊纹理。
class PrismBlurBudget {
  PrismBlurBudget._();

  static const int maxConcurrent = 8;
  static int active = 0;

  static bool tryAcquire() {
    if (active >= maxConcurrent) {
      return false;
    }
    active++;
    return true;
  }

  static void release() {
    if (active > 0) {
      active--;
    }
  }
}

/// 关注页增量刷新中「状态刚变化」条目的 Liquid Glass 虚化聚焦入场动效：
/// - 仅在 [transitionToken] 大于 0 且发生变化（或首次挂载时仍在有效窗口内）播放一次；
/// - 液态玻璃开启时叠加 `ImageFilter.blur(6 -> 0)` 与极轻主色通透光泽闪现；
/// - 纯色模式或减弱动效下优雅降级为轻量缩放 + 淡入；
/// - 动画完成后自动释放模糊纹理与并发配额，静止零开销。
class PrismGlassArrival extends StatefulWidget {
  const PrismGlassArrival({
    super.key,
    required this.transitionToken,
    this.highlight = false,
    this.maxBlurSigma = 6.0,
    required this.child,
  });

  final int transitionToken;
  final bool highlight;
  final double maxBlurSigma;
  final Widget child;

  @override
  State<PrismGlassArrival> createState() => _PrismGlassArrivalState();
}

class _PrismGlassArrivalState extends State<PrismGlassArrival> with SingleTickerProviderStateMixin {
  static final _spring = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 360),
    bounce: 0.14,
  );

  late final AnimationController _controller = AnimationController.unbounded(
    vsync: this,
    value: 1.0,
  )..addStatusListener(_handleStatus);

  bool _hasBlurSlot = false;
  int _lastToken = 0;

  @override
  void initState() {
    super.initState();
    _lastToken = widget.transitionToken;
    if (widget.transitionToken > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _triggerArrival();
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant PrismGlassArrival oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.transitionToken != _lastToken) {
      _lastToken = widget.transitionToken;
      if (widget.transitionToken > 0) {
        _triggerArrival();
      }
    }
  }

  void _triggerArrival() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _releaseBlurSlot();
      _controller.value = 1.0;
      return;
    }
    if (!_hasBlurSlot && LiquidGlassScope.of(context)) {
      _hasBlurSlot = PrismBlurBudget.tryAcquire();
    }
    _controller
      ..value = 0.0
      ..animateWith(SpringSimulation(_spring, 0.0, 1.0, 0.0));
  }

  void _handleStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed || status == AnimationStatus.dismissed) {
      _releaseBlurSlot();
    }
  }

  void _releaseBlurSlot() {
    if (_hasBlurSlot) {
      _hasBlurSlot = false;
      PrismBlurBudget.release();
    }
  }

  @override
  void dispose() {
    _releaseBlurSlot();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final glass = LiquidGlassScope.of(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final raw = _controller.value;
        final t = clampDouble(raw, 0.0, 1.0);
        if (t >= 0.999 && !_controller.isAnimating) {
          return child!;
        }
        final sigma = (glass && _hasBlurSlot) ? widget.maxBlurSigma * (1.0 - t) : 0.0;
        final scale = 0.95 + 0.05 * raw;
        final glowAlpha = widget.highlight ? 0.12 * (1.0 - t) : 0.0;

        Widget core = child!;
        if (glowAlpha > 0.004) {
          core = Stack(
            fit: StackFit.passthrough,
            children: [
              core,
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: AppShape.md,
                      color: scheme.primary.withValues(alpha: glowAlpha),
                    ),
                  ),
                ),
              ),
            ],
          );
        }
        if (sigma > 0.05) {
          core = ImageFiltered(
            enabled: true,
            imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: core,
          );
        }
        return Opacity(
          opacity: 0.15 + 0.85 * t,
          child: Transform.scale(
            scale: scale,
            child: core,
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// 刷新启动瞬间的轻度 Liquid Glass 呼吸/虚化脉动（约 180ms 降落再柔和聚焦回清晰）。
///
/// 每次 [trigger] 变为 `true`（或 [pulseKey] 递增）时触发一次短暂脉动，
/// 给用户明确的「已开始刷新」触感而不打断内容阅读。
class PrismGlassRefreshPulse extends StatefulWidget {
  const PrismGlassRefreshPulse({
    super.key,
    required this.pulseKey,
    this.maxBlurSigma = 3.2,
    required this.child,
  });

  final int pulseKey;
  final double maxBlurSigma;
  final Widget child;

  @override
  State<PrismGlassRefreshPulse> createState() => _PrismGlassRefreshPulseState();
}

class _PrismGlassRefreshPulseState extends State<PrismGlassRefreshPulse> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1.0,
  );

  @override
  void didUpdateWidget(covariant PrismGlassRefreshPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pulseKey != oldWidget.pulseKey && widget.pulseKey > 0) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = 1.0;
      } else {
        _controller.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final glass = LiquidGlassScope.of(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final progress = clampDouble(_controller.value, 0.0, 1.0);
        if (progress >= 0.999) {
          return child!;
        }
        // 0 -> 0.35 快速进入轻微失焦，0.35 -> 1.0 柔和聚焦回清晰
        final intensity = progress < 0.35 ? (progress / 0.35) : (1.0 - (progress - 0.35) / 0.65);
        final eased = Curves.easeOutCubic.transform(clampDouble(intensity, 0.0, 1.0));
        final sigma = glass ? widget.maxBlurSigma * eased : 0.0;
        final scale = 1.0 - 0.015 * eased;
        final opacity = 1.0 - 0.16 * eased;

        Widget core = child!;
        if (sigma > 0.05) {
          core = ImageFiltered(
            enabled: true,
            imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: core,
          );
        }
        return Opacity(
          opacity: opacity,
          child: Transform.scale(
            scale: scale,
            child: core,
          ),
        );
      },
      child: widget.child,
    );
  }
}
