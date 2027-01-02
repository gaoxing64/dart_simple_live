import 'dart:async';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// 零 Material 依赖的系统动态取色（莫奈 / 系统强调色）种子提取服务。
///
/// 通过 `DynamicColorPlugin` 直接读取：
/// - Android 12+：`CorePalette.primary.get(40)`
/// - macOS / Windows / Linux GTK：`getAccentColor()`
class SystemAccentService extends GetxService with WidgetsBindingObserver {
  static SystemAccentService get instance => Get.find<SystemAccentService>();

  static SystemAccentService? get maybeInstance =>
      Get.isRegistered<SystemAccentService>() ? Get.find<SystemAccentService>() : null;

  final Rxn<Color> systemSeed = Rxn<Color>();

  Future<SystemAccentService> init() async {
    WidgetsBinding.instance.addObserver(this);
    await refresh();
    return this;
  }

  Future<void> refresh() async {
    try {
      final corePalette = await DynamicColorPlugin.getCorePalette();
      if (corePalette != null) {
        systemSeed.value = Color(corePalette.primary.get(40));
        return;
      }
      final accentColor = await DynamicColorPlugin.getAccentColor();
      if (accentColor != null) {
        systemSeed.value = accentColor;
      }
    } catch (_) {
      // 部分老旧系统或测试环境无动态色通道时静默回退为预设种子色。
    }
  }

  @override
  void didChangePlatformBrightness() {
    unawaited(refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(refresh());
    }
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }
}
