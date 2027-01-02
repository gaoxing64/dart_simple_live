import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/lens_content.dart';
import 'package:prism_ui/prism_ui.dart';

/// 悬浮四 Tab 胶囊栏占用的顶部安全高度：`viewSwitcherHeight (44) + 2 × segmentedControlOverhangY (10)`。
const double kFloatingTabBarOverlayHeight = viewSwitcherHeight + segmentedControlOverhangY * 2;

// 与 prism_ui SegmentedControl 同源的物理参数（按 44dp 高度换算，ratio = 36 / 28）。
const double _kInset = 4.0;
const double _kThumbHeight = viewSwitcherHeight - 2 * _kInset;
const double _kRatio = _kThumbHeight / 28.0;
const double _kLiftX = 12.0 * _kRatio;
const double _kLiftY = 8.0 * _kRatio;
const double _kShadowBlur = 3.0 * _kRatio;
const double _kShadowOffset = 7.0 * _kRatio;
const double _kDragReach = 12.0;
const double _kLiftDistance = 25.0 * _kRatio;

const double _kLiftK = 600.0;
const double _kLiftC = 48.0;
const double _kFollowK = 500.0;
const double _kFollowC = 39.0;
const double _kSlideK = 240.25;
const double _kSlideC = 26.35;
const double _kStretchK = 162.0;
const double _kStretchC = 7.6;
const double _kStretchGain = 1.2e-4;
const double _kStretchArea = 1.07;

const double _kPressedLabelOpacity = 0.2;
final _kDimSpring = SpringDescription(mass: 1, stiffness: 169, damping: 26);

class _Frame extends ChangeNotifier {
  void bump() => notifyListeners();
}

/// 悬浮在滚动内容之上的等宽胶囊分段切换栏。
///
/// 与 `prism_ui` 内置 `SegmentedControl`（不透明纯色底轨）不同：
/// - 液态玻璃开启（`standard` / `ultra`）时，底轨采用原生 `LiquidGlass(style: LiquidGlassStyle.pill)`
///   绘制真毛玻璃/折射底轨与浮层阴影，让从背后滚过的聊天消息、SC 卡片与设置项透出柔和模糊；
/// - 液态玻璃关闭时，自动降级为带轻阴影的莫奈纯色悬浮胶囊，零着色器开销且保留全部物理弹簧与拖拽微动效；
/// - 传入 [controller] 时可与 `TabBarView` 横向滑页实时跟手联动。
class PrismFloatingTabBar<T> extends StatefulWidget {
  const PrismFloatingTabBar({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
    this.controller,
  });

  final List<(T, String)> segments;
  final T value;
  final ValueChanged<T> onChanged;
  final TabController? controller;

  @override
  State<PrismFloatingTabBar<T>> createState() => _PrismFloatingTabBarState<T>();
}

class _PrismFloatingTabBarState<T> extends State<PrismFloatingTabBar<T>> with SingleTickerProviderStateMixin {
  final _frame = _Frame();
  late final Ticker _ticker = createTicker(_tick);
  Duration _elapsed = Duration.zero;

  double _x = 0;
  double _vx = 0;
  double _lift = 0;
  double _vlift = 0;
  double _stretch = 1;
  double _vstretch = 0;

  late int _target;
  double _segmentWidth = 1;
  double _width = 0;
  bool _instant = false;
  bool _rtl = false;
  bool _glass = false;
  bool _dragging = false;
  double _grab = 0;
  double _finger = 0;
  List<TextPainter> _labels = const [];
  List<Object?> _labelInputs = const [];

  @override
  void initState() {
    super.initState();
    _target = _indexOf(widget.value);
    widget.controller?.animation?.addListener(_onControllerAnimation);
  }

  int _indexOf(T value) => widget.segments.indexWhere((segment) => segment.$1 == value);

  double _centerOf(int index) {
    final center = _kInset + (index + 0.5) * _segmentWidth;
    return _rtl ? _width - center : center;
  }

  double get _leftmost => _centerOf(_rtl ? widget.segments.length - 1 : 0);
  double get _rightmost => _centerOf(_rtl ? 0 : widget.segments.length - 1);

  int _indexAt(double x) {
    final from = _rtl ? _width - x : x;
    return ((from - _kInset) / _segmentWidth).floor().clamp(0, widget.segments.length - 1);
  }

  double get _goal => _dragging ? _finger : _centerOf(math.max(_target, 0));

  double get _liftGoal => _dragging || (_goal - _x).abs() > _kLiftDistance ? 1 : 0;

  void _onControllerAnimation() {
    final controller = widget.controller;
    if (!mounted || _dragging || controller == null || !controller.indexIsChanging) {
      final anim = controller?.animation;
      if (!mounted || _dragging || anim == null || widget.segments.isEmpty) {
        return;
      }
      final progress = anim.value.clamp(0.0, (widget.segments.length - 1).toDouble());
      final center = _kInset + (progress + 0.5) * _segmentWidth;
      final desired = _rtl ? _width - center : center;
      if ((desired - _x).abs() > 0.25) {
        _x = desired;
        _vx = 0;
        _frame.bump();
      }
    }
  }

  @override
  void didUpdateWidget(covariant PrismFloatingTabBar<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.animation?.removeListener(_onControllerAnimation);
      widget.controller?.animation?.addListener(_onControllerAnimation);
    }
    if (_dragging) {
      return;
    }
    final index = _indexOf(widget.value);
    if (index >= 0 && index != _target) {
      _target = index;
      _wake();
    }
    _target = index;
  }

  @override
  void dispose() {
    widget.controller?.animation?.removeListener(_onControllerAnimation);
    _ticker.dispose();
    _frame.dispose();
    _disposeLabels();
    super.dispose();
  }

  void _disposeLabels() {
    for (final label in _labels) {
      label.dispose();
    }
  }

  List<TextPainter> _labelsFor({
    required TextStyle style,
    required TextScaler scaler,
    required TextDirection direction,
  }) {
    final inputs = <Object?>[
      style,
      scaler,
      direction,
      _segmentWidth,
      for (final (_, label) in widget.segments) label,
    ];
    if (!listEquals(inputs, _labelInputs)) {
      _disposeLabels();
      _labelInputs = inputs;
      _labels = [
        for (final (_, label) in widget.segments)
          TextPainter(
            text: TextSpan(text: label, style: style),
            maxLines: 1,
            ellipsis: '…',
            textScaler: scaler,
            textDirection: direction,
          )..layout(maxWidth: _segmentWidth),
      ];
    }
    return _labels;
  }

  void _wake() {
    if (_instant) {
      _rest();
      _frame.bump();
    } else if (!_ticker.isActive) {
      _elapsed = Duration.zero;
      _ticker.start();
    }
  }

  void _rest() {
    _x = _goal;
    _lift = _liftGoal;
    _stretch = 1;
    _vx = _vlift = _vstretch = 0;
  }

  void _tick(Duration elapsed) {
    final dt = ((elapsed - _elapsed).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _elapsed = elapsed;
    _advance(dt);
    if (_settled()) {
      _rest();
      _ticker.stop();
    }
    _frame.bump();
  }

  void _advance(double dt) {
    if (dt <= 0) return;
    final steps = (dt / 0.004).ceil();
    final h = dt / steps;
    final k = _dragging ? _kFollowK : _kSlideK;
    final c = _dragging ? _kFollowC : _kSlideC;
    for (var i = 0; i < steps; i++) {
      _vx += (k * (_goal - _x) - c * _vx) * h;
      _x += _vx * h;
      _vlift += (_kLiftK * (_liftGoal - _lift) - _kLiftC * _vlift) * h;
      _lift += _vlift * h;
      final stretching = 1 + _kStretchGain * _vx.abs() / _kRatio;
      _vstretch += (_kStretchK * (stretching - _stretch) - _kStretchC * _vstretch) * h;
      _stretch += _vstretch * h;
    }
  }

  bool _settled() =>
      (_goal - _x).abs() < 0.01 &&
      _vx.abs() < 0.05 &&
      (_liftGoal - _lift).abs() < 0.002 &&
      _vlift.abs() < 0.01 &&
      (_stretch - 1).abs() < 0.003 &&
      _vstretch.abs() < 0.03;

  double get _glassLift => _glass ? LensGlass.seen(_lift) : 0;

  Rect get _lens {
    final stretch = _stretch.clamp(0.7, 1.6);
    final lift = _lift.clamp(0.0, 1.0);
    final width = (_segmentWidth + 2 * _kLiftX * lift) * stretch;
    final height = (_kThumbHeight + 2 * _kLiftY * lift) / math.pow(stretch, _kStretchArea);
    return Rect.fromCenter(
      center: Offset(_x, viewSwitcherHeight / 2),
      width: width,
      height: height,
    );
  }

  bool _grabs(Offset position) => _indexOf(widget.value) >= 0 && (position.dx - _x).abs() <= _lens.width / 2;

  void _handleDown(DragDownDetails details) {
    _dragging = true;
    _grab = details.localPosition.dx - _x;
    _finger = _x;
    _wake();
  }

  void _handleUpdate(DragUpdateDetails details) {
    _finger = (details.localPosition.dx - _grab).clamp(_leftmost - _kDragReach, _rightmost + _kDragReach);
    _wake();
  }

  void _handleEnd(DragEndDetails details) => _release(_indexAt(_finger));

  void _handleCancel() {
    if (_dragging) {
      _release(_indexOf(widget.value));
    }
  }

  void _release(int index) {
    _dragging = false;
    if (index < 0) {
      _wake();
      return;
    }
    _target = index;
    _wake();
    final option = widget.segments[index].$1;
    if (option != widget.value) {
      widget.onChanged(option);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _dragging) return;
      final held = _indexOf(widget.value);
      if (held >= 0 && held != _target) {
        _target = held;
        _wake();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    _instant = MediaQuery.disableAnimationsOf(context);
    _glass = LiquidGlassScope.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final count = widget.segments.length;
    final index = _indexOf(widget.value);
    final regular = AppTextStyle.subheadline.of(context).toTabular.copyWith(color: colorScheme.onSurfaceVariant);
    final chosen = regular.copyWith(
      color: colorScheme.onPrimary,
      fontWeight: FontWeight.w500,
    );

    return _ControlBox(
      height: viewSwitcherHeight,
      child: RepaintBoundary(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final segmentWidth = (width - 2 * _kInset) / math.max(1, count);
            final rtl = direction == TextDirection.rtl;
            if (width != _width || segmentWidth != _segmentWidth || rtl != _rtl) {
              _width = width;
              _segmentWidth = segmentWidth;
              _rtl = rtl;
              if (!_ticker.isActive && !_dragging) {
                _x = _goal;
              }
            }
            final labels = _labelsFor(style: chosen, scaler: scaler, direction: direction);
            return RawGestureDetector(
              behavior: HitTestBehavior.translucent,
              gestures: {
                _ThumbDrag: GestureRecognizerFactoryWithHandlers<_ThumbDrag>(
                  _ThumbDrag.new,
                  (drag) => drag
                    ..grabs = _grabs
                    ..dragStartBehavior = DragStartBehavior.down
                    ..onDown = _handleDown
                    ..onUpdate = _handleUpdate
                    ..onEnd = _handleEnd
                    ..onCancel = _handleCancel,
                ),
              },
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: _FloatingTrack(glass: _glass),
                  ),
                  _OutsideLens(
                    lens: () => index >= 0 ? _lens : null,
                    repaint: _frame,
                    child: RepaintBoundary(
                      child: Padding(
                        padding: const EdgeInsets.all(_kInset),
                        child: Row(
                          children: [
                            for (final (option, label) in widget.segments)
                              Expanded(
                                child: _Segment(
                                  selected: option == widget.value,
                                  label: label,
                                  style: regular,
                                  onPressed: () => widget.onChanged(option),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (index >= 0)
                    AnimatedBuilder(
                      animation: _frame,
                      builder: (context, _) {
                        final lift = _glassLift;
                        return Positioned.fromRect(
                          rect: _lens,
                          child: RepaintBoundary(
                            child: IgnorePointer(
                              child: LensGlass(
                                lift: lift,
                                fill: colorScheme.primary,
                                dispersion: 0,
                                shadow: BoxShadow(
                                  color: colorScheme.shadow.withValues(alpha: 0.06),
                                  blurRadius: _kShadowBlur,
                                  offset: const Offset(0, _kShadowOffset),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  if (index >= 0)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: _bent(
                          colorScheme: colorScheme,
                          labels: CustomPaint(
                            painter: _LensLabels(
                              () => _lens,
                              () => _glassLift,
                              (colorScheme.onPrimary, colorScheme.onSurface),
                              _glass,
                              labels,
                              _segmentWidth,
                              _rtl,
                              _frame,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _bent({required ColorScheme colorScheme, required Widget labels}) {
    if (!_glass || !LensContent.bendsIn(context)) {
      return labels;
    }
    return AnimatedBuilder(
      animation: _frame,
      builder: (context, child) => LensContent(
        rect: _lens,
        textDirection: TextDirection.ltr,
        lift: _glassLift,
        style: LiquidGlassStyle.lensContent(colorScheme).copyWith(
          refraction: 8,
          dispersion: 1.5,
          rimBlur: 1,
        ),
        ground: SurfaceLevel.floatingOf(colorScheme).colorOf(colorScheme),
        child: child!,
      ),
      child: labels,
    );
  }
}

class _FloatingTrack extends StatelessWidget {
  const _FloatingTrack({required this.glass});

  final bool glass;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    if (glass) {
      return LiquidGlass(
        style: LiquidGlassStyle.pill(scheme),
        shadows: dockShadows(scheme),
      );
    }
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: SurfaceLevel.floatingOf(scheme).colorOf(scheme),
        shape: AppShape.full,
        shadows: dockShadows(scheme),
      ),
    );
  }
}

class _ThumbDrag extends HorizontalDragGestureRecognizer {
  bool Function(Offset position) grabs = (_) => false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (grabs(event.localPosition)) {
      super.addAllowedPointer(event);
    }
  }
}

class _Segment extends StatefulWidget {
  const _Segment({
    required this.selected,
    required this.label,
    required this.style,
    required this.onPressed,
  });

  final bool selected;
  final String label;
  final TextStyle style;
  final VoidCallback onPressed;

  @override
  State<_Segment> createState() => _SegmentState();
}

class _SegmentState extends State<_Segment> with SingleTickerProviderStateMixin {
  late final AnimationController _opacity = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );

  @override
  void dispose() {
    _opacity.dispose();
    super.dispose();
  }

  void _fadeTo(double target) {
    if (!mounted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _opacity.value = target;
      return;
    }
    _opacity.animateWith(
      SpringSimulation(
        _kDimSpring,
        _opacity.value,
        target,
        _opacity.velocity,
        tolerance: const Tolerance(distance: 1e-3, velocity: 1e-2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        if (!selected) {
          _fadeTo(_kPressedLabelOpacity);
        }
      },
      onPointerUp: (_) => _fadeTo(1),
      onPointerCancel: (_) => _fadeTo(1),
      child: PressSurface(
        fill: const Color(0x00000000),
        shape: AppShape.full,
        look: PressLook.none,
        ringStandsOff: selected,
        selected: selected,
        childFills: true,
        onPressed: selected ? () {} : widget.onPressed,
        child: Center(
          child: AnimatedBuilder(
            animation: _opacity,
            builder: (context, child) => Opacity(
              opacity: _opacity.value.clamp(0.0, 1.0),
              child: child,
            ),
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: widget.style,
            ),
          ),
        ),
      ),
    );
  }
}

class _LensLabels extends CustomPainter {
  _LensLabels(
    this.lens,
    this.glassLift,
    this.inks,
    this.glass,
    this.labels,
    this.segmentWidth,
    this.rtl,
    Listenable repaint,
  ) : super(repaint: repaint);

  final Rect Function() lens;
  final double Function() glassLift;
  final (Color, Color) inks;
  final bool glass;
  final List<TextPainter> labels;
  final double segmentWidth;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipPath(AppShape.full.getOuterPath(lens()));
    final color = Color.lerp(inks.$1, inks.$2, glassLift())!;
    for (final (index, label) in labels.indexed) {
      final span = label.text! as TextSpan;
      if (span.style!.color != color) {
        label.text = TextSpan(
          text: span.text,
          style: span.style!.copyWith(color: color),
        );
      }
      final center = _kInset + (index + 0.5) * segmentWidth;
      final left = (rtl ? size.width - center : center) - label.width / 2;
      label.paint(canvas, Offset(left, (size.height - label.height) / 2));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LensLabels oldDelegate) =>
      oldDelegate.inks != inks ||
      oldDelegate.glass != glass ||
      oldDelegate.labels != labels ||
      oldDelegate.segmentWidth != segmentWidth ||
      oldDelegate.rtl != rtl;
}

class _ControlBox extends SingleChildRenderObjectWidget {
  const _ControlBox({required this.height, super.child});

  final double height;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderControlBox(height);

  @override
  void updateRenderObject(BuildContext context, _RenderControlBox renderObject) {
    renderObject.height = height;
  }
}

class _RenderControlBox extends RenderProxyBox {
  _RenderControlBox(this._height);

  double _height;

  set height(double value) {
    if (value != _height) {
      _height = value;
      markNeedsLayoutForSizedByParentChange();
    }
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.constrain(Size(constraints.maxWidth, _height));

  @override
  void performLayout() {
    child?.layout(BoxConstraints.tight(size));
  }
}

class _OutsideLens extends SingleChildRenderObjectWidget {
  const _OutsideLens({
    required this.lens,
    required this.repaint,
    super.child,
  });

  final Rect? Function() lens;
  final Listenable repaint;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderOutsideLens(lens, repaint);

  @override
  void updateRenderObject(BuildContext context, _RenderOutsideLens renderObject) {
    renderObject
      ..lens = lens
      ..repaint = repaint;
  }
}

class _RenderOutsideLens extends RenderProxyBox {
  _RenderOutsideLens(this.lens, this._repaint);

  Rect? Function() lens;
  Listenable _repaint;

  set repaint(Listenable value) {
    if (value == _repaint) return;
    if (attached) {
      _repaint.removeListener(markNeedsPaint);
      value.addListener(markNeedsPaint);
    }
    _repaint = value;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _repaint.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _repaint.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    final hole = lens();
    if (hole == null) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    final outside = Path.combine(
      ui.PathOperation.difference,
      Path()..addRect(Rect.fromLTRB(-64, -64, size.width + 64, size.height + 64)),
      AppShape.full.getOuterPath(hole),
    );
    layer = context.pushClipPath(
      needsCompositing,
      offset,
      Offset.zero & size,
      outside,
      super.paint,
      oldLayer: layer as ClipPathLayer?,
    );
  }
}
