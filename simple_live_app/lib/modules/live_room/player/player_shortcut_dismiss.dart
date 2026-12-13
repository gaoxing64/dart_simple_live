/// 有快捷键的模态底部抽屉：再按一次同一个键就收起（呼出/收起循环）。
///
/// 为什么抽屉要自己认键：右侧面板是 SmartDialog 的 Overlay，不碰键盘焦点，
/// 播放器的 `PlayerShortcuts` 在它打开时照常收键（G/Q 的循环就在那里判）；
/// 底部抽屉是 `showModalBottomSheet` 推的模态路由，会接管焦点，播放器那边
/// 收不到按键。所以抽屉得自己挂一份与播放器同源的绑定。
///
/// 只给**有快捷键**的抽屉套：多一个 `autofocus` 的 `Focus` 会拿走焦点，
/// 没有快捷键的抽屉平白改变键盘行为没有收益。
library;

import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/models/shortcut_binding.dart';

Widget dismissOnShortcut(PlayerShortcut action, Widget child) {
  return Obx(() {
    final settings = AppSettingsController.instance;
    // 总开关关掉或这个动作被设成「不设置」时，抽屉保持原来的行为（只能点选/返回键关）。
    final binding = settings.keyboardControl.value ? settings.bindingFor(action) : null;
    if (binding == null) {
      return child;
    }
    return CallbackShortcuts(
      bindings: {
        SingleActivator(
          binding.key,
          shift: binding.shift,
          control: binding.ctrl,
          alt: binding.alt,
          meta: binding.meta,
          // 与 PlayerShortcuts 同一口径：系统重复事件一律不认。默认 true 时长按
          // Q/G 会在抽屉弹出后继续触发，第一次 Get.back 关掉抽屉，后面的重复
          // 事件会落到直播间路由上，把页面一起弹掉。
          includeRepeats: false,
        ): () => Get.back(),
      },
      child: Focus(autofocus: true, child: child),
    );
  });
}
