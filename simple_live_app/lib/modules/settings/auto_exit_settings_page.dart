import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/settings/settings_action.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';
import 'package:simple_live_app/widgets/settings/settings_switch.dart';

class AutoExitSettingsPage extends GetView<AppSettingsController> {
  const AutoExitSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PrismPageScaffold(
      title: "定时关闭设置",
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          BottomPadding.of(context, minimum: 20),
        ),
        children: [
          SettingsCard(
            child: Column(
              children: [
                Obx(
                  () => SettingsSwitch(
                    value: controller.autoExitEnable.value,
                    title: "启用定时关闭",
                    onChanged: (e) {
                      controller.setAutoExitEnable(e);
                    },
                  ),
                ),
                Obx(
                  () => Visibility(
                    visible: controller.autoExitEnable.value,
                    child: AppStyle.divider,
                  ),
                ),
                Obx(
                  () => Visibility(
                    visible: controller.autoExitEnable.value,
                    child: SettingsAction(
                      title: "自动关闭时间",
                      value: "${controller.autoExitDuration.value ~/ 60}小时${controller.autoExitDuration.value % 60}分钟",
                      subtitle: "从进入直播间开始倒计时",
                      onTap: () {
                        setTimer(context);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void setTimer(BuildContext context) async {
    final current = controller.autoExitDuration.value;
    final hourCtrl = TextEditingController(text: (current ~/ 60).toString());
    final minCtrl = TextEditingController(text: (current % 60).toString());
    final result = await showFloatingDialog<Duration>(
      context: context,
      child: Builder(
        builder: (dialogContext) => AlertDialog(
          title: "自动关闭时间",
          hasFields: true,
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text("取消"),
            ),
            TextButton(
              onPressed: () {
                final h = int.tryParse(hourCtrl.text.trim()) ?? 0;
                final m = int.tryParse(minCtrl.text.trim()) ?? 0;
                if (h < 0 || m < 0 || m > 59 || (h == 0 && m == 0)) {
                  AppOverlay.showToast("请输入有效的小时和分钟（分钟 0–59）");
                  return;
                }
                Navigator.of(dialogContext).pop(Duration(hours: h, minutes: m));
              },
              child: const Text("确定"),
            ),
          ],
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: hourCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(hintText: "小时"),
                ),
              ),
              AppStyle.hGap8,
              const Text("小时"),
              AppStyle.hGap12,
              Expanded(
                child: TextField(
                  controller: minCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(hintText: "分钟"),
                ),
              ),
              AppStyle.hGap8,
              const Text("分钟"),
            ],
          ),
        ),
      ),
    );
    hourCtrl.dispose();
    minCtrl.dispose();
    if (result == null || result.inMinutes <= 0) {
      return;
    }
    controller.setAutoExitDuration(result.inMinutes);
  }
}
