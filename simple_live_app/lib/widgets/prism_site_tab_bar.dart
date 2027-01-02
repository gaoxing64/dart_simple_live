import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/lens_content.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/widgets/horizontal_edge_fade.dart';

// 与 prism_ui SegmentedControl 同源的二阶弹簧参数（mass = 1, s⁻²）。
const double _kSlideK = 240.25;
const double _kSlideC = 26.35;
const double _kFollowK = 500.0;
const double _kFollowC = 39.0;
const double _kLiftK = 600.0;
const double _kLiftC = 48.0;
const double _kStretchK = 162.0;
const double _kStretchC = 7.6;
const double _kStretchGain = 1.2e-4;
const double _kStretchArea = 1.07;
const double _kLiftDistance = 24.0;
const double _kLiftPadX = 6.0;
const double _kLiftPadY = 3.0;
const double _kDragReach = 12.0;
const double _kItemGap = 4.0;
const double _kShadowBlur = 6.0;
const double _kShadowOffset = 4.0;

class _Frame extends ChangeNotifier {
  void bump() => notifyListeners();
}

/// Prism 风格的平台切换胶囊栏（无外框底轨 + `LensGlass` 物理弹簧透镜动效）。
///
/// - 选中胶囊由二阶弹簧驱动，在不等宽平台项之间同步插值中心与宽度；
/// - 滑动途中带等面积果冻拉伸与微抬升，液态玻璃开启时抬升为透明折射透镜，
///   关闭时降格为莫奈纯色滑块并保留全部弹簧微动效；
/// - 支持点击切换、直接按住滑块左右拖动切换，并与 `TabController.animation`
///   （下方 `TabBarView` 横向手势滑页）实时跟手联动；
/// - 外层包裹滚动感知 [HorizontalEdgeFade]，未溢出与贴边端零渐变。
class PrismSiteTabBar extends StatefulWidget implements PreferredSizeWidget {
  const PrismSiteTabBar({
    required this.controller,
    this.sites,
    this.height = 44,
    this.compact = false,
    super.key,
  });

  final TabController controller;
  final List<Site>? sites;
  final double height;

  /// 紧凑纯 Logo 模式（如首页展开搜索时隐藏平台名称，仅保留图标以便随时切平台）。
  final bool compact;

  @override
  Size get preferredSize => Size.fromHeight(height);

  @override
  State<PrismSiteTabBar> createState() => _PrismSiteTabBarState();
}

class _PrismSiteTabBarState extends State<PrismSiteTabBar> with TickerProviderStateMixin {
  final _frame = _Frame();
  final _stackKey = GlobalKey(debugLabel: 'PrismSiteTabBarStack');
  final _scrollController = ScrollController();
  late final Ticker _ticker = createTicker(_tick);
  late final AnimationController _compactAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: widget.compact ? 1.0 : 0.0,
  );
  late final Animation<double> _compactCurve = CurvedAnimation(
    parent: _compactAnim,
    curve: Easing.emphasizedDecelerate,
    reverseCurve: Curves.easeInOutCubic,
  );

  List<Site> get _sites => widget.sites ?? Sites.supportSites;
  List<GlobalKey> _itemKeys = const [];
  List<Rect> _itemRects = const [];

  Duration _elapsed = Duration.zero;
  double _x = 0;
  double _vx = 0;
  double _w = 0;
  double _vw = 0;
  double _lift = 0;
  double _vlift = 0;
  double _stretch = 1;
  double _vstretch = 0;

  int _selectedIndex = 0;
  double _goalX = 0;
  double _goalW = 0;
  bool _measured = false;
  bool _dragging = false;
  double _grabOffset = 0;
  double _fingerX = 0;
  bool _glass = false;
  bool _instant = false;

  double get _pillHeight => math.max(24.0, widget.height - 8.0);

  @override
  void initState() {
    super.initState();
    _selectedIndex = _clampedIndex(widget.controller.index);
    _syncItemKeys();
    widget.controller.addListener(_onControllerChanged);
    widget.controller.animation?.addListener(_onControllerAnimation);
    _compactCurve.addListener(_onCompactTick);
    _scheduleMeasure(snap: true);
  }

  void _onCompactTick() {
    if (!mounted) return;
    _scheduleMeasure(snap: true);
  }

  @override
  void didUpdateWidget(covariant PrismSiteTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      oldWidget.controller.animation?.removeListener(_onControllerAnimation);
      widget.controller.addListener(_onControllerChanged);
      widget.controller.animation?.addListener(_onControllerAnimation);
      _selectedIndex = _clampedIndex(widget.controller.index);
    }
    if (oldWidget.compact != widget.compact) {
      if (_instant) {
        _compactAnim.value = widget.compact ? 1.0 : 0.0;
        _scheduleMeasure(snap: true);
      } else if (widget.compact) {
        _compactAnim.forward();
      } else {
        _compactAnim.reverse();
      }
    }
    if (oldWidget.sites != widget.sites || _itemKeys.length != _sites.length) {
      _syncItemKeys();
      _selectedIndex = _clampedIndex(widget.controller.index);
      _scheduleMeasure(snap: true);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    widget.controller.animation?.removeListener(_onControllerAnimation);
    _compactCurve.removeListener(_onCompactTick);
    _compactAnim.dispose();
    _ticker.dispose();
    _frame.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  int _clampedIndex(int value) {
    if (_sites.isEmpty) return 0;
    return value.clamp(0, _sites.length - 1);
  }

  void _syncItemKeys() {
    _itemKeys = List<GlobalKey>.generate(
      _sites.length,
      (i) => GlobalKey(debugLabel: 'SiteTabPill_$i'),
    );
    _itemRects = const [];
    _measured = false;
  }

  void _scheduleMeasure({bool snap = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _measureRects(snap: snap);
    });
  }

  void _measureRects({bool snap = false}) {
    final stackBox = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    if (stackBox == null || !stackBox.hasSize) {
      return;
    }
    final rects = <Rect>[];
    for (final key in _itemKeys) {
      final box = key.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) {
        return;
      }
      final topLeft = box.localToGlobal(Offset.zero, ancestor: stackBox);
      rects.add(topLeft & box.size);
    }
    _itemRects = rects;
    _measured = rects.isNotEmpty;
    if (!_measured) return;

    final target = _rectForIndex(_selectedIndex);
    _goalX = target.center.dx;
    _goalW = target.width;
    if (snap || (!_ticker.isActive && !_dragging)) {
      _x = _goalX;
      _w = _goalW;
      _vx = _vw = _vlift = _vstretch = 0;
      _lift = 0;
      _stretch = 1;
    }
    _frame.bump();
  }

  Rect _rectForIndex(int index) {
    if (_itemRects.isEmpty) return Rect.zero;
    return _itemRects[_clampedIndex(index)];
  }

  (double x, double w) _interpolateAt(double position) {
    if (_itemRects.isEmpty) return (0, 0);
    final clamped = position.clamp(0.0, (_itemRects.length - 1).toDouble());
    final lo = clamped.floor();
    final hi = clamped.ceil();
    if (lo == hi) {
      final r = _itemRects[lo];
      return (r.center.dx, r.width);
    }
    final t = clamped - lo;
    final a = _itemRects[lo];
    final b = _itemRects[hi];
    return (
      lerpDouble(a.center.dx, b.center.dx, t)!,
      lerpDouble(a.width, b.width, t)!,
    );
  }

  int _indexAt(double dx) {
    if (_itemRects.isEmpty) return 0;
    var best = 0;
    var bestDist = double.infinity;
    for (var i = 0; i < _itemRects.length; i++) {
      final d = (_itemRects[i].center.dx - dx).abs();
      if (d < bestDist) {
        bestDist = d;
        best = i;
      }
    }
    return best;
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final next = _clampedIndex(widget.controller.index);
    if (next == _selectedIndex) return;
    setState(() {
      _selectedIndex = next;
    });
    if (!_measured) {
      _scheduleMeasure(snap: true);
      return;
    }
    final target = _rectForIndex(next);
    _goalX = target.center.dx;
    _goalW = target.width;
    if (!_dragging) {
      _wake();
    }
    _ensureVisible(next);
  }

  void _onControllerAnimation() {
    if (!mounted || !_measured || _dragging || widget.controller.indexIsChanging) {
      return;
    }
    final anim = widget.controller.animation;
    if (anim == null) return;
    final (tx, tw) = _interpolateAt(anim.value);
    if ((tx - _goalX).abs() < 0.05 && (tw - _goalW).abs() < 0.05) {
      return;
    }
    _goalX = tx;
    _goalW = tw;
    _x = tx;
    _w = tw;
    _vx = _vw = 0;
    _frame.bump();
  }

  void _ensureVisible(int index) {
    // 仅驱动本栏自身的横向 ScrollController，绝不调用 Scrollable.ensureVisible：
    // 后者会沿祖先链向上误滚动 IndexedPage 的竖向 PageView，导致桌面端在分类页
    // 切换平台时页面突然上跳、闪出上方的关注页内容。
    if (!_measured || !_scrollController.hasClients || index < 0 || index >= _itemRects.length) {
      return;
    }
    final pos = _scrollController.position;
    if (pos.maxScrollExtent <= 0) {
      return;
    }
    final rect = _itemRects[index];
    final targetCenter = rect.center.dx + 8.0;
    final desiredOffset = (targetCenter - pos.viewportDimension / 2).clamp(0.0, pos.maxScrollExtent);
    if ((desiredOffset - pos.pixels).abs() < 1.0) {
      return;
    }
    if (_instant) {
      _scrollController.jumpTo(desiredOffset);
    } else {
      _scrollController.animateTo(
        desiredOffset,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  double get _liftGoal {
    if (_dragging) return 1.0;
    return (_goalX - _x).abs() > _kLiftDistance ? 1.0 : 0.0;
  }

  Rect get _lens {
    final stretch = _stretch.clamp(0.7, 1.6);
    final lift = _lift.clamp(0.0, 1.0);
    final width = (_w + 2 * _kLiftPadX * lift) * stretch;
    final height = (_pillHeight + 2 * _kLiftPadY * lift) / math.pow(stretch, _kStretchArea);
    return Rect.fromCenter(
      center: Offset(_x, widget.height / 2),
      width: width,
      height: height,
    );
  }

  double get _glassLift => _glass ? LensGlass.seen(_lift) : 0.0;

  bool _grabs(Offset position) {
    if (!_measured || _itemRects.isEmpty) return false;
    return (position.dx - _x).abs() <= _lens.width / 2;
  }

  void _handleDown(DragDownDetails details) {
    if (!_measured) return;
    _dragging = true;
    _grabOffset = details.localPosition.dx - _x;
    _fingerX = _x;
    _wake();
  }

  void _handleUpdate(DragUpdateDetails details) {
    if (!_measured || _itemRects.isEmpty) return;
    final minX = _itemRects.first.center.dx - _kDragReach;
    final maxX = _itemRects.last.center.dx + _kDragReach;
    _fingerX = (details.localPosition.dx - _grabOffset).clamp(minX, maxX);
    final nearest = _rectForIndex(_indexAt(_fingerX));
    _goalX = _fingerX;
    _goalW = nearest.width;
    _wake();
  }

  void _handleEnd(DragEndDetails details) {
    final target = _indexAt(_fingerX);
    _finishDrag(target);
  }

  void _handleCancel() {
    if (_dragging) {
      _finishDrag(_selectedIndex);
    }
  }

  void _finishDrag(int index) {
    _dragging = false;
    final clamped = _clampedIndex(index);
    final rect = _rectForIndex(clamped);
    _goalX = rect.center.dx;
    _goalW = rect.width;
    _wake();
    if (clamped != widget.controller.index) {
      AppHaptics.selection();
      widget.controller.animateTo(clamped);
      _ensureVisible(clamped);
    }
  }

  void _onTapSite(int index) {
    if (index == _selectedIndex && widget.controller.index == index) {
      return;
    }
    AppHaptics.selection();
    widget.controller.animateTo(index);
    _ensureVisible(index);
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
    _x = _goalX;
    _w = _goalW;
    _lift = _liftGoal;
    _stretch = 1;
    _vx = _vw = _vlift = _vstretch = 0;
  }

  void _tick(Duration elapsed) {
    final dt = ((elapsed - _elapsed).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _elapsed = elapsed;
    if (dt > 0) {
      final steps = (dt / 0.004).ceil();
      final h = dt / steps;
      final k = _dragging ? _kFollowK : _kSlideK;
      final c = _dragging ? _kFollowC : _kSlideC;
      final lg = _liftGoal;
      for (var i = 0; i < steps; i++) {
        _vx += (k * (_goalX - _x) - c * _vx) * h;
        _x += _vx * h;
        _vw += (k * (_goalW - _w) - c * _vw) * h;
        _w += _vw * h;
        _vlift += (_kLiftK * (lg - _lift) - _kLiftC * _vlift) * h;
        _lift += _vlift * h;
        final targetStretch = 1 + _kStretchGain * _vx.abs();
        _vstretch += (_kStretchK * (targetStretch - _stretch) - _kStretchC * _vstretch) * h;
        _stretch += _vstretch * h;
      }
    }
    if (_isSettled()) {
      _rest();
      _ticker.stop();
    }
    _frame.bump();
  }

  bool _isSettled() =>
      (_goalX - _x).abs() < 0.05 &&
      _vx.abs() < 0.05 &&
      (_goalW - _w).abs() < 0.05 &&
      _vw.abs() < 0.05 &&
      (_liftGoal - _lift).abs() < 0.002 &&
      _vlift.abs() < 0.01 &&
      (_stretch - 1).abs() < 0.003 &&
      _vstretch.abs() < 0.03;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    _glass = LiquidGlassScope.of(context);
    _instant = MediaQuery.disableAnimationsOf(context);
    final list = _sites;

    return SizedBox(
      height: widget.height,
      child: HorizontalEdgeFade(
        fadeExtent: 16,
        child: SingleChildScrollView(
          controller: _scrollController,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: RawGestureDetector(
            behavior: HitTestBehavior.translucent,
            gestures: {
              _LensDrag: GestureRecognizerFactoryWithHandlers<_LensDrag>(
                _LensDrag.new,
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
              key: _stackKey,
              clipBehavior: Clip.none,
              alignment: Alignment.centerLeft,
              children: [
                AnimatedBuilder(
                  animation: _frame,
                  builder: (context, _) {
                    if (!_measured || _w <= 0) {
                      return const SizedBox.shrink();
                    }
                    final lift = _glassLift;
                    return Positioned.fromRect(
                      rect: _lens,
                      child: IgnorePointer(
                        child: RepaintBoundary(
                          child: LensGlass(
                            lift: lift,
                            fill: scheme.secondaryContainer,
                            dispersion: 0,
                            shadow: BoxShadow(
                              color: scheme.shadow.withValues(alpha: 0.08),
                              blurRadius: _kShadowBlur,
                              offset: const Offset(0, _kShadowOffset),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: AnimatedBuilder(
                    animation: _compactCurve,
                    builder: (context, _) {
                      final compactProgress = _compactCurve.value.clamp(0.0, 1.0);
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < list.length; i++) ...[
                            if (i > 0) const SizedBox(width: _kItemGap),
                            _SiteTabPill(
                              key: _itemKeys[i],
                              site: list[i],
                              selected: i == _selectedIndex,
                              measured: _measured,
                              compactProgress: compactProgress,
                              height: _pillHeight,
                              scheme: scheme,
                              onTap: () => _onTapSite(i),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LensDrag extends HorizontalDragGestureRecognizer {
  bool Function(Offset position) grabs = (_) => false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (grabs(event.localPosition)) {
      super.addAllowedPointer(event);
    }
  }
}

class _SiteTabPill extends StatelessWidget {
  const _SiteTabPill({
    super.key,
    required this.site,
    required this.selected,
    required this.measured,
    required this.compactProgress,
    required this.height,
    required this.scheme,
    required this.onTap,
  });

  final Site site;
  final bool selected;
  final bool measured;
  final double compactProgress;
  final double height;
  final ColorScheme scheme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final horizontalPadding = lerpDouble(14.0, 9.0, compactProgress)!;
    final labelFactor = (1.0 - compactProgress).clamp(0.0, 1.0);
    final labelOpacity = (1.0 - compactProgress * 1.4).clamp(0.0, 1.0);

    final pillContent = SizedBox(
      height: height,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              site.logo,
              width: 20,
              height: 20,
            ),
            if (labelFactor > 0.01)
              ClipRect(
                child: Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: labelFactor,
                  child: Opacity(
                    opacity: labelOpacity,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppStyle.hGap8,
                        Text(
                          site.name,
                          maxLines: 1,
                          softWrap: false,
                          style: AppTextStyle.footnote.of(context, emphasized: selected).copyWith(
                                color: selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    // 测量完成前先显示静态选中底色，避免首帧闪烁；测量完成后由滑动 LensGlass 统一绘制。
    final bgColor = selected && !measured ? scheme.secondaryContainer : AppPalette.transparent;

    Widget surface = PressSurface(
      fill: bgColor,
      shape: AppShape.full,
      look: PressLook.none,
      onPressed: onTap,
      child: pillContent,
    );
    if (compactProgress > 0.5) {
      surface = Tooltip(
        message: site.name,
        child: surface,
      );
    }

    return Semantics(
      selected: selected,
      button: true,
      label: site.name,
      child: surface,
    );
  }
}
