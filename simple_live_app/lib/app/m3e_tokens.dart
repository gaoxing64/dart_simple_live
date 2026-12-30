import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:haptic_feedback/haptic_feedback.dart';
import 'package:material_ui/material_ui.dart';

/// Material 3 Expressive 形状刻度与容器圆角规则。
///
/// 全站圆角统一从这里取数，避免各页面各自写死魔数：
/// - `extraSmall` (4): 分段列表项内接角、紧凑角标
/// - `small` (8): 小标签、紧凑行交互
/// - `medium` (12): 侧栏选中托底、芯片
/// - `large` (16): 直播间卡片、列表项、输入框、弹出菜单
/// - `largeIncreased` (20): 设置分组卡片、详情卡片、右侧抽屉
/// - `extraLarge` (28): 对话框、底部弹窗、Hero 品牌头卡
/// - `full` (999): 胶囊按钮、人气/状态徽标、搜索框、平台切换胶囊
abstract final class M3EShape {
  static const double none = 0;
  static const double extraSmall = 4;
  static const double small = 8;
  static const double medium = 12;
  static const double large = 16;
  static const double largeIncreased = 20;
  static const double extraLarge = 28;
  static const double full = 999;

  static const BorderRadius radiusExtraSmall = BorderRadius.all(Radius.circular(extraSmall));
  static const BorderRadius radiusSmall = BorderRadius.all(Radius.circular(small));
  static const BorderRadius radiusMedium = BorderRadius.all(Radius.circular(medium));
  static const BorderRadius radiusLarge = BorderRadius.all(Radius.circular(large));
  static const BorderRadius radiusLargeIncreased = BorderRadius.all(Radius.circular(largeIncreased));
  static const BorderRadius radiusExtraLarge = BorderRadius.all(Radius.circular(extraLarge));
  static const BorderRadius radiusFull = BorderRadius.all(Radius.circular(full));

  /// M3 Expressive 分段列表圆角：首项外大内小，中间全小，末项内小外大，单项全大。
  static BorderRadius segmentedRadius(int index, int count) {
    if (count <= 1) {
      return radiusLargeIncreased;
    }
    const outer = Radius.circular(largeIncreased);
    const inner = Radius.circular(extraSmall);
    if (index == 0) {
      return const BorderRadius.vertical(top: outer, bottom: inner);
    }
    if (index == count - 1) {
      return const BorderRadius.vertical(top: inner, bottom: outer);
    }
    return radiusExtraSmall;
  }
}

/// Material 3 Expressive 弹簧与强调动效参数。
abstract final class M3EMotion {
  static const Duration fast = Duration(milliseconds: 180);
  static const Duration medium = Duration(milliseconds: 280);
  static const Duration slow = Duration(milliseconds: 420);

  static const Curve emphasized = Curves.easeInOutCubicEmphasized;
  static const Curve emphasizedDecelerate = Curves.easeOutCubic;
  static const Curve emphasizedAccelerate = Curves.easeInCubic;

  static final SpringDescription spatialFast = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 220),
    bounce: 0.18,
  );

  static final SpringDescription spatialDefault = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 350),
    bounce: 0.22,
  );

  static final SpringDescription effectsFast = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 180),
  );

  /// 尊重系统「减弱动态效果」设置：关闭动画时时长归零。
  static Duration durationOf(BuildContext context, Duration normal) {
    return MediaQuery.disableAnimationsOf(context) ? Duration.zero : normal;
  }
}

/// 关键交互节点的轻触觉反馈（仅移动端生效，桌面端与 Web 静默跳过）。
abstract final class M3EHaptics {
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
