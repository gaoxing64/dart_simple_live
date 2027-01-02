import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/controller/base_controller.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';

class DanmuShieldController extends BaseController {
  final TextEditingController textEditingController = TextEditingController();
  final AppSettingsController settingsController = Get.find<AppSettingsController>();
  void add() {
    final keyword = textEditingController.text.trim();
    if (keyword.isEmpty) {
      AppOverlay.showToast("请输入关键词");
      return;
    }

    settingsController.addShieldList(keyword);
    textEditingController.text = "";
  }

  void remove(String item) {
    settingsController.removeShieldList(item);
  }

  @override
  void onClose() {
    textEditingController.dispose();
    super.onClose();
  }
}
