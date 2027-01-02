import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/models/layout/live_room_panel_layout.dart';
import 'package:simple_live_app/widgets/settings/settings_number.dart';

/// 全局浮层控制器，彻底替代 `flutter_smart_dialog`。
///
/// 统一托管：
/// - Toast / 通知横幅（接入 `prism_ui` 原生 `BannerHost`，随液态玻璃档位自动切换玻璃/纯色）
/// - 全局 Loading 遮罩（使用 `prism_ui` 原生 `ActivityIndicator`）
/// - 右侧滑出面板（保留 `keepSingle` 原地切内容语义与 `isRightPanelOpen` 状态探测）
abstract final class AppOverlay {
  static final ValueNotifier<String?> _loadingMessage = ValueNotifier<String?>(null);
  static final ValueNotifier<bool> _loadingVisible = ValueNotifier<bool>(false);
  static final ValueNotifier<_RightPanelEntry?> _rightPanel = ValueNotifier<_RightPanelEntry?>(null);
  static BannerHostState? _bannerHost;
  static int _toastSeq = 0;
  static final ValueNotifier<_FallbackToast?> _fallbackToast = ValueNotifier<_FallbackToast?>(null);
  static Timer? _fallbackTimer;

  static void _attachBannerHost(BannerHostState? host) {
    _bannerHost = host;
  }

  /// 当前是否存在可被 Esc / 侧键优先关闭的浮层（右侧面板或加载层）。
  static bool get hasActiveOverlay => _rightPanel.value != null || _loadingVisible.value;

  /// 当前是否打开了右侧滑出面板。
  static bool get hasRightPanel => _rightPanel.value != null;

  /// 指定标题的右侧面板是否正挂着。
  static bool isRightPanelOpen(String title) => _rightPanel.value?.title == title;

  /// 弹出轻量提示（优先走 `prism_ui` `BannerHost`，无宿主时走内建兜底浮条）。
  static void showToast(
    String msg, {
    BannerLevel level = BannerLevel.info,
    VoidCallback? onTap,
  }) {
    if (msg.isEmpty) {
      return;
    }
    final host = _bannerHost;
    if (host != null && host.mounted) {
      host.show(msg, level: level, onTap: onTap);
      return;
    }
    // 兜底（例如尚未挂载 BannerHost 的早期启动期或单元测试环境）
    _fallbackTimer?.cancel();
    _fallbackToast.value = _FallbackToast(id: ++_toastSeq, message: msg);
    _fallbackTimer = Timer(const Duration(seconds: 2), () {
      _fallbackToast.value = null;
    });
  }

  static void showLoading({String msg = ''}) {
    _loadingMessage.value = msg.isEmpty ? null : msg;
    _loadingVisible.value = true;
  }

  static Future<void> dismissLoading() async {
    _loadingVisible.value = false;
    _loadingMessage.value = null;
  }

  static Future<void> dismiss() => dismissLoading();

  static void showRightPanel({
    required String title,
    Widget? titleTrailing,
    Function()? onDismiss,
    required Widget child,
    double width = kDefaultLiveRoomRightPanelWidth,
    double? matchWidth,
    double maxViewportFraction = kRightPanelMaxViewportFraction,
  }) {
    final focus = FocusManager.instance.primaryFocus;
    if (focus?.context?.widget is EditableText) {
      focus?.unfocus();
    }
    _rightPanel.value = _RightPanelEntry(
      title: title,
      titleTrailing: titleTrailing,
      onDismiss: onDismiss,
      child: child,
      preferredWidth: width,
      matchWidth: matchWidth,
      maxViewportFraction: maxViewportFraction,
    );
  }

  static void hideRightPanel({bool invokeCallback = false}) {
    final current = _rightPanel.value;
    _rightPanel.value = null;
    if (invokeCallback) {
      current?.onDismiss?.call();
    }
  }

  static Future<void> hideRightPanelAsync({bool invokeCallback = false}) async {
    hideRightPanel(invokeCallback: invokeCallback);
    await Future<void>.delayed(Duration.zero);
  }

  /// 优先关闭最上层浮层（供 Esc 与鼠标侧键返回链调用）。
  static bool dismissTopOverlay() {
    if (_rightPanel.value != null) {
      hideRightPanel();
      return true;
    }
    if (_loadingVisible.value) {
      _loadingVisible.value = false;
      _loadingMessage.value = null;
      return true;
    }
    return false;
  }

  @visibleForTesting
  static void resetForTest() {
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    _fallbackToast.value = null;
    _loadingVisible.value = false;
    _loadingMessage.value = null;
    _rightPanel.value = null;
    _bannerHost = null;
  }
}

class _FallbackToast {
  const _FallbackToast({required this.id, required this.message});
  final int id;
  final String message;
}

class _RightPanelEntry {
  const _RightPanelEntry({
    required this.title,
    this.titleTrailing,
    required this.onDismiss,
    required this.child,
    required this.preferredWidth,
    required this.matchWidth,
    required this.maxViewportFraction,
  });

  final String title;
  final Widget? titleTrailing;
  final Function()? onDismiss;
  final Widget child;
  final double preferredWidth;
  final double? matchWidth;
  final double maxViewportFraction;
}

/// 挂载在 `PrismApp.builder` 内部的全局浮层宿主。
class AppOverlayHost extends StatefulWidget {
  const AppOverlayHost({super.key, required this.child});

  final Widget child;

  @override
  State<AppOverlayHost> createState() => _AppOverlayHostState();
}

class _AppOverlayHostState extends State<AppOverlayHost> {
  BannerHostState? _attachedHost;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _attachedHost = BannerHost.maybeOf(context);
    AppOverlay._attachBannerHost(_attachedHost);
  }

  @override
  void dispose() {
    if (AppOverlay._bannerHost == _attachedHost) {
      AppOverlay._attachBannerHost(null);
    }
    _attachedHost = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        const _RightPanelLayer(),
        const _LoadingLayer(),
        const _FallbackToastLayer(),
      ],
    );
  }
}

class _RightPanelLayer extends StatefulWidget {
  const _RightPanelLayer();

  @override
  State<_RightPanelLayer> createState() => _RightPanelLayerState();
}

class _RightPanelLayerState extends State<_RightPanelLayer> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    reverseDuration: const Duration(milliseconds: 160),
    value: AppOverlay._rightPanel.value != null ? 1.0 : 0.0,
  );
  late final Animation<double> _slide = CurvedAnimation(
    parent: _anim,
    curve: Easing.emphasizedDecelerate,
    reverseCurve: Curves.easeInCubic,
  );

  /// 退场动画期间保留上一份内容供丝滑滑出；逻辑状态（hasRightPanel）已在按下瞬间置空。
  _RightPanelEntry? _displayed = AppOverlay._rightPanel.value;

  @override
  void initState() {
    super.initState();
    AppOverlay._rightPanel.addListener(_onPanelChanged);
    _anim.addStatusListener(_onAnimStatus);
  }

  @override
  void dispose() {
    AppOverlay._rightPanel.removeListener(_onPanelChanged);
    _anim.removeStatusListener(_onAnimStatus);
    _anim.dispose();
    super.dispose();
  }

  void _onPanelChanged() {
    final next = AppOverlay._rightPanel.value;
    if (next != null) {
      setState(() {
        _displayed = next;
      });
      if (_anim.status != AnimationStatus.completed && _anim.status != AnimationStatus.forward) {
        final instant = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
        if (instant) {
          _anim.value = 1.0;
        } else {
          _anim.forward();
        }
      }
      return;
    }
    if (_displayed != null) {
      final instant = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (instant) {
        setState(() {
          _displayed = null;
          _anim.value = 0.0;
        });
      } else {
        setState(() {});
        _anim.reverse();
      }
    }
  }

  void _onAnimStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && AppOverlay._rightPanel.value == null && mounted) {
      setState(() {
        _displayed = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = _displayed;
    if (entry == null) {
      return const SizedBox.shrink();
    }
    final active = AppOverlay._rightPanel.value != null;
    final scheme = context.colorScheme;
    final mediaQuery = MediaQuery.of(context);
    final rightInset = mediaQuery.padding.right;
    final bottomInset = mediaQuery.viewInsets.bottom;
    final panelWidth = resolveRightPanelWidth(
      preferredWidth: entry.preferredWidth,
      viewportWidth: mediaQuery.size.width,
      rightInset: rightInset,
      matchWidth: entry.matchWidth,
      maxViewportFraction: entry.maxViewportFraction,
    );
    final glass = LiquidGlassScope.of(context);
    final surfaceColor = SurfaceLevel.floatingOf(scheme).colorOf(scheme);

    Widget panelBody = SizedBox(
      width: panelWidth,
      height: double.infinity,
      child: Overlay.wrap(
        child: SurfaceScope(
          level: SurfaceLevel.floatingOf(scheme),
          child: Padding(
            padding: EdgeInsets.only(
              top: mediaQuery.padding.top,
              right: rightInset,
              bottom: bottomInset > 0 ? bottomInset : mediaQuery.padding.bottom,
            ),
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              removeBottom: true,
              removeLeft: true,
              removeRight: true,
              child: MediaQuery.removeViewInsets(
                context: context,
                removeBottom: true,
                child: SettingsNumberSliderScope(
                  inline: true,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: '返回',
                              onPressed: () {
                                AppOverlay.hideRightPanel(invokeCallback: true);
                              },
                              icon: const GlyphIcon(Glyphs.arrowBack, size: 22),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      entry.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTextStyle.headline.of(context),
                                    ),
                                  ),
                                  if (entry.titleTrailing != null) ...[
                                    const SizedBox(width: 8),
                                    entry.titleTrailing!,
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      Expanded(child: entry.child),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final shape = AppShape.of(
      const BorderRadius.horizontal(left: Radius.circular(AppCorner.xl)),
    );

    Widget panel;
    if (glass) {
      panel = LiquidGlass(
        style: LiquidGlassStyle.menu(scheme),
        borderRadius: const BorderRadius.horizontal(
          left: Radius.circular(AppCorner.xl),
        ),
        shadows: menuShadows(scheme),
        child: Surface(
          color: AppPalette.transparent,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: panelBody,
        ),
      );
    } else {
      panel = DecoratedBox(
        decoration: ShapeDecoration(
          shape: shape,
          shadows: menuShadows(scheme),
        ),
        child: Surface(
          color: surfaceColor,
          shape: shape.copyWith(
            side: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.45),
              width: 0.5,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: panelBody,
        ),
      );
    }

    return Positioned.fill(
      child: IgnorePointer(
        ignoring: !active,
        child: Stack(
          children: [
            // 使用 opaque + onPointerDown 立即关闭并阻止穿透到下层视频 DoubleTapGestureRecognizer，
            // 消除原本 translucent + onTap 的 300ms 手势竞技场等待延迟。
            Positioned.fill(
              child: Listener(
                key: const ValueKey('right-panel-dismiss-barrier'),
                behavior: HitTestBehavior.opaque,
                onPointerDown: (_) => AppOverlay.hideRightPanel(),
                child: const SizedBox.expand(),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: AnimatedBuilder(
                animation: _slide,
                builder: (context, child) => FractionalTranslation(
                  translation: Offset(1.0 - _slide.value, 0),
                  child: child,
                ),
                child: panel,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadingLayer extends StatelessWidget {
  const _LoadingLayer();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AppOverlay._loadingVisible,
      builder: (context, visible, _) {
        if (!visible) {
          return const SizedBox.shrink();
        }
        final scheme = context.colorScheme;
        return Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            child: ColoredBox(
              color: scheme.scrim.withValues(alpha: 0.25),
              child: Center(
                child: ValueListenableBuilder<String?>(
                  valueListenable: AppOverlay._loadingMessage,
                  builder: (context, msg, _) {
                    final inner = Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 20,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const ActivityIndicator(size: 36),
                          if (msg != null && msg.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(
                              msg,
                              style: AppTextStyle.footnote.of(context),
                            ),
                          ],
                        ],
                      ),
                    );
                    if (LiquidGlassScope.of(context)) {
                      return LiquidGlass(
                        style: LiquidGlassStyle.menu(scheme),
                        borderRadius: AppRadius.lg,
                        shadows: menuShadows(scheme),
                        child: inner,
                      );
                    }
                    return Surface(
                      color: SurfaceLevel.floatingOf(scheme).colorOf(scheme),
                      shape: AppShape.lg,
                      elevation: 6,
                      child: inner,
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FallbackToastLayer extends StatelessWidget {
  const _FallbackToastLayer();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<_FallbackToast?>(
      valueListenable: AppOverlay._fallbackToast,
      builder: (context, toast, _) {
        if (toast == null) {
          return const SizedBox.shrink();
        }
        final scheme = context.colorScheme;
        return Positioned(
          left: 24,
          right: 24,
          bottom: 48 + MediaQuery.paddingOf(context).bottom,
          child: IgnorePointer(
            child: Center(
              child: Surface(
                color: scheme.inverseSurface,
                shape: AppShape.full,
                elevation: 4,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        AppIcons.info,
                        size: 16,
                        color: scheme.onInverseSurface,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          toast.message,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.footnote.of(context).copyWith(color: scheme.onInverseSurface),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
