import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:haptic_feedback/haptic_feedback.dart';
import 'package:prism_ui/prism_ui.dart';

/// 液态玻璃三档画质配置。
///
/// - [off]：彻底关闭 `LiquidGlassScope` 与 `LiquidGlassHost`，零着色器、零模糊与离屏捕获开销，
///   表面降格为纯色（莫奈取色 / HCT 主题色），同时保留 `NavigationDock` / `Switch` /
///   `SegmentedControl` / `AlertDialog` 的全部弹性融合微动效。
/// - [standard]（默认）：轻盈单层磨砂通透感，关闭高开销色散与双层雾化。
/// - [ultra]：完整 Liquid Glass 着色器（折射、色散、双层雾化、对比度自适应与边缘高光）。
enum LiquidGlassLevel {
  off(0, null, '关闭（纯色）', '零模糊与折射开销，回归莫奈纯色并保留融合微动效'),
  standard(1, LiquidGlassQuality.standard, '通透', '轻量磨砂通透质感，关闭色散与双层雾化，兼顾观感与性能'),
  ultra(2, LiquidGlassQuality.ultra, '极致', '完整液态玻璃折射、色散与边缘高光，适合高性能设备');

  const LiquidGlassLevel(
    this.storageValue,
    this.quality,
    this.label,
    this.description,
  );

  final int storageValue;
  final LiquidGlassQuality? quality;
  final String label;
  final String description;

  /// 全平台默认「通透 (standard)」，低性能设备可手动降级为 [off]。
  static const LiquidGlassLevel defaultLevel = LiquidGlassLevel.standard;

  static LiquidGlassLevel fromStorage(int? value) => switch (value) {
        0 => LiquidGlassLevel.off,
        2 => LiquidGlassLevel.ultra,
        _ => LiquidGlassLevel.standard,
      };
}

/// 配色风格枚举的中文标签与存储映射扩展。
extension ColorStyleExt on ColorStyle {
  String get label => switch (this) {
        ColorStyle.soft => '柔和',
        ColorStyle.vivid => '鲜明',
        ColorStyle.tinted => '浸染',
        ColorStyle.monochrome => '单色',
      };

  static ColorStyle fromStorage(int? value) {
    if (value == null || value < 0 || value >= ColorStyle.values.length) {
      return ColorStyle.soft;
    }
    return ColorStyle.values[value];
  }
}

/// 统一的 Prism 主题构建器。
abstract final class AppTheme {
  static const Color defaultSeedColor = Color(0xff3498db);

  static final Map<String, ThemeData> _cache = {};

  static ThemeData buildThemeData({
    required Color seedColor,
    required Brightness brightness,
    ColorStyle style = ColorStyle.soft,
    String? fontFamily,
  }) {
    final key = '${seedColor.toARGB32()}|${brightness.index}|${style.index}|${fontFamily ?? ''}';
    return _cache.putIfAbsent(key, () {
      final scheme = ColorScheme.fromSeed(
        seedColor: seedColor,
        brightness: brightness,
        style: style,
      );
      return ThemeData(
        colorScheme: scheme,
        fontFamily: fontFamily,
      );
    });
  }

  static ThemeData light({
    Color seedColor = defaultSeedColor,
    ColorStyle style = ColorStyle.soft,
    String? fontFamily,
  }) =>
      buildThemeData(
        seedColor: seedColor,
        brightness: Brightness.light,
        style: style,
        fontFamily: fontFamily,
      );

  static ThemeData dark({
    Color seedColor = defaultSeedColor,
    ColorStyle style = ColorStyle.soft,
    String? fontFamily,
  }) =>
      buildThemeData(
        seedColor: seedColor,
        brightness: Brightness.dark,
        style: style,
        fontFamily: fontFamily,
      );
}

/// 关键交互节点的轻触觉反馈（仅移动端生效，桌面端与 Web 静默跳过）。
abstract final class AppHaptics {
  static bool get _supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);
  static bool? _canVibrate;

  static void selection() {
    if (_supported) {
      HapticFeedback.selectionClick();
    }
  }

  static void light() {
    if (_supported) {
      HapticFeedback.lightImpact();
    }
  }

  static void medium() {
    if (_supported) {
      HapticFeedback.mediumImpact();
    }
  }

  static Future<void> success() => _vibrate(HapticsType.success);

  static Future<void> warning() => _vibrate(HapticsType.warning);

  static Future<void> error() => _vibrate(HapticsType.error);

  static Future<void> _vibrate(HapticsType type) async {
    if (!_supported) return;
    try {
      _canVibrate ??= await Haptics.canVibrate();
      if (_canVibrate ?? false) await Haptics.vibrate(type);
    } catch (_) {
      // 触觉反馈属于非关键增强，吞掉平台异常避免逃逸为未捕获异步错误。
    }
  }
}

/// 等宽数字特性：用于在线人数、倒计时、观看时长、步进器与统计数据，避免数字跳动。
const List<FontFeature> kTabularFigures = <FontFeature>[
  FontFeature.tabularFigures(),
];

/// 语义状态与通用色板辅助（替代 `Colors.red` / `Colors.green` / `Colors.orange` 等 Material 常量）。
abstract final class AppPalette {
  static const Color transparent = Color(0x00000000);
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);
  static const Color red = Color(0xFFFF3B30);
  static const Color green = Color(0xFF34C759);
  static const Color orange = Color(0xFFFF9500);
  static const Color amber = Color(0xFFFFCC00);
  static const Color blue = Color(0xFF007AFF);
  static const Color pink = Color(0xFFFF2D55);
  static const Color orangeAccent = Color(0xFFFFAB40);
  static const Color grey = Color(0xFF8E8E93);
  static const Color black87 = Color(0xDD000000);
  static const Color black54 = Color(0x8A000000);
  static const Color black45 = Color(0x73000000);
  static const Color black38 = Color(0x61000000);
  static const Color black26 = Color(0x42000000);
  static const Color white70 = Color(0xB3FFFFFF);
  static const Color white60 = Color(0x99FFFFFF);
  static const Color white54 = Color(0x8AFFFFFF);
  static const Color white38 = Color(0x62FFFFFF);
  static const Color white30 = Color(0x4DFFFFFF);
  static const Color white24 = Color(0x3DFFFFFF);
  static const Color white12 = Color(0x1FFFFFFF);
}
