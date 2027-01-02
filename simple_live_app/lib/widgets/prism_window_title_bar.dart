import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/services/window_service.dart';
import 'package:window_manager/window_manager.dart';

/// 桌面端一体化标题栏默认高度。
const double kPrismWindowTitleBarHeight = 36.0;

/// 桌面端 Prism 一体化窗口标题栏（零 Material 依赖）。
///
/// - 底色随 `SurfaceLevel.page.colorOf(scheme)` 实时同步深浅色、莫奈动态取色与配色风格；
/// - Windows / Linux：左侧应用标识 + 中间全宽拖拽区（双击最大化/还原）+ 右侧最小化 / 最大化 / 关闭按钮；
/// - macOS：左侧为原生红绿灯预留空间 + 全宽拖拽区；
/// - 全屏或桌面小窗（PiP）时自动隐藏，占 0 高度。
class PrismWindowTitleBar extends StatelessWidget {
  const PrismWindowTitleBar({
    super.key,
    this.title = 'Golive',
    this.forceShow,
    this.isMacOSOverride,
  });

  final String title;

  /// 测试用覆盖显隐，生产环境留空以自动读取 [WindowService]。
  final bool? forceShow;

  /// 测试用平台覆盖，生产环境留空以自动读取 `Platform.isMacOS`。
  final bool? isMacOSOverride;

  @override
  Widget build(BuildContext context) {
    if (forceShow != null) {
      return forceShow! ? _buildBar(context, isMaximized: false) : const SizedBox.shrink();
    }
    final service = Get.isRegistered<WindowService>() ? WindowService.instance : null;
    if (service == null) {
      return _buildBar(context, isMaximized: false);
    }
    return Obx(() {
      if (!service.showCustomTitleBar) {
        return const SizedBox.shrink();
      }
      return _buildBar(context, isMaximized: service.isMaximized.value);
    });
  }

  Widget _buildBar(BuildContext context, {required bool isMaximized}) {
    final scheme = context.colorScheme;
    final bg = SurfaceLevel.page.colorOf(scheme);
    final isMacOS = isMacOSOverride ?? Platform.isMacOS;

    return ColoredBox(
      color: bg,
      child: SizedBox(
        height: kPrismWindowTitleBarHeight,
        child: Row(
          children: [
            Expanded(
              child: DragToMoveArea(
                child: Padding(
                  padding: EdgeInsets.only(left: isMacOS ? 72 : 12, right: 8),
                  child: Row(
                    children: [
                      if (!isMacOS) ...[
                        ClipRSuperellipse(
                          borderRadius: AppRadius.all(4),
                          child: Image.asset(
                            'assets/images/logo.png',
                            width: 16,
                            height: 16,
                            errorBuilder: (_, __, ___) => const SizedBox(width: 16, height: 16),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.caption1.of(context, emphasized: true).copyWith(
                                color: scheme.onSurface.withValues(alpha: 0.85),
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (!isMacOS) ...[
              _WindowControlButton(
                tooltip: '最小化',
                icon: Remix.subtract_line,
                onPressed: () => windowManager.minimize(),
              ),
              _WindowControlButton(
                tooltip: isMaximized ? '向下还原' : '最大化',
                icon: isMaximized ? Remix.checkbox_multiple_blank_line : Remix.checkbox_blank_line,
                iconSize: isMaximized ? 13 : 12,
                onPressed: () async {
                  if (isMaximized) {
                    await windowManager.unmaximize();
                  } else {
                    await windowManager.maximize();
                  }
                },
              ),
              _WindowControlButton(
                tooltip: '关闭',
                icon: Remix.close_line,
                iconSize: 16,
                isClose: true,
                onPressed: () => windowManager.close(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WindowControlButton extends StatefulWidget {
  const _WindowControlButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.iconSize = 15,
    this.isClose = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final double iconSize;
  final bool isClose;

  @override
  State<_WindowControlButton> createState() => _WindowControlButtonState();
}

class _WindowControlButtonState extends State<_WindowControlButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final Color bg;
    final Color fg;
    if (widget.isClose && (_hovered || _pressed)) {
      bg = _pressed ? const Color(0xFFC42B1C) : const Color(0xFFE81123);
      fg = AppPalette.white;
    } else if (_pressed) {
      bg = scheme.onSurface.withValues(alpha: 0.14);
      fg = scheme.onSurface;
    } else if (_hovered) {
      bg = scheme.onSurface.withValues(alpha: 0.08);
      fg = scheme.onSurface;
    } else {
      bg = AppPalette.transparent;
      fg = scheme.onSurfaceVariant;
    }

    return Semantics(
      button: true,
      label: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onPressed,
          child: ColoredBox(
            color: bg,
            child: SizedBox(
              width: 44,
              height: kPrismWindowTitleBarHeight,
              child: Center(
                child: Icon(
                  widget.icon,
                  size: widget.iconSize,
                  color: fg,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
