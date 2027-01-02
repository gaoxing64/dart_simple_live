import 'dart:io';

import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/routes/route_path.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/settings/settings_action.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';
import 'package:simple_live_app/widgets/settings/settings_number.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';
import 'package:simple_live_app/widgets/settings/settings_switch.dart';

class DanmuSettingsPage extends StatelessWidget {
  const DanmuSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PrismPageScaffold(
      title: "弹幕设置",
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          BottomPadding.of(context, minimum: 20),
        ),
        children: const [
          DanmuSettingsView(),
        ],
      ),
    );
  }
}

class DanmuSettingsView extends GetView<AppSettingsController> {
  final Function()? onTapDanmuShield;
  final DanmakuController? danmakuController;
  final RxBool? liveDanmuEnabled;
  final ValueChanged<bool>? onLiveDanmuChanged;

  const DanmuSettingsView({
    this.onTapDanmuShield,
    this.danmakuController,
    this.liveDanmuEnabled,
    this.onLiveDanmuChanged,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SettingsSectionHeader("弹幕筛选", topPadding: 8),
        SettingsCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SettingsAction(
                title: "关键词屏蔽",
                onTap: onTapDanmuShield ?? () => AppRouter.pushNamed(RoutePath.kSettingsDanmuShield),
              ),
              AppStyle.divider,
              Obx(
                () => SettingsSwitch(
                  title: "弹幕去重",
                  subtitle: "过滤短时间内的重复弹幕，防止刷屏",
                  value: controller.danmakuMaskEnable.value,
                  onChanged: (e) {
                    controller.setDanmakuMaskEnable(e);
                  },
                ),
              ),
            ],
          ),
        ),
        const SettingsSectionHeader("弹幕设置"),
        SettingsCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (liveDanmuEnabled != null)
                Obx(
                  () => SettingsSwitch(
                    title: "弹幕开关",
                    subtitle: "仅切换当前播放窗格，不改全局默认设置",
                    value: liveDanmuEnabled!.value,
                    onChanged: (value) => onLiveDanmuChanged?.call(value),
                  ),
                )
              else
                Obx(
                  () => SettingsSwitch(
                    title: "默认开关",
                    value: controller.danmuEnable.value,
                    onChanged: (e) {
                      controller.setDanmuEnable(e);
                    },
                  ),
                ),
              AppStyle.divider,
              Obx(
                () => SettingsSwitch(
                  title: "格式化颜色",
                  subtitle: "开启后，新弹幕的彩色文字显示为白色，表情图片保持原样",
                  value: controller.danmuFormatColorEnable.value,
                  onChanged: (e) {
                    controller.setDanmuFormatColorEnable(e);
                  },
                ),
              ),
              AppStyle.divider,
              Obx(
                () => SettingsNumber(
                  title: "显示区域",
                  value: (controller.danmuArea.value * 100).toInt(),
                  min: 10,
                  max: 100,
                  step: 10,
                  unit: "%",
                  onChanged: (e) {
                    controller.setDanmuArea(e / 100.0);
                    updateDanmuOption(
                      danmakuController?.option.copyWith(area: e / 100.0),
                    );
                  },
                ),
              ),
              AppStyle.divider,
              Obx(
                () => SettingsNumber(
                  title: "不透明度",
                  value: (controller.danmuOpacity.value * 100).toInt(),
                  min: 10,
                  max: 100,
                  step: 10,
                  unit: "%",
                  onChanged: (e) {
                    controller.setDanmuOpacity(e / 100.0);
                    updateDanmuOption(
                      danmakuController?.option.copyWith(opacity: e / 100.0),
                    );
                  },
                ),
              ),
              AppStyle.divider,
              Obx(
                () => SettingsNumber(
                  title: "字体大小",
                  value: controller.danmuSize.toInt(),
                  min: 8,
                  max: 48,
                  onChanged: (e) {
                    controller.setDanmuSize(e.toDouble());
                    // 跟随缩放开启时，实际字号由播放器按视频区高度换算后下发；
                    // 这里直写基准值会先闪一下未缩放的字号
                    if (!controller.danmakuFontClamped.value) {
                      updateDanmuOption(
                        danmakuController?.option.copyWith(fontSize: e.toDouble()),
                      );
                    }
                  },
                ),
              ),
              AppStyle.divider,
              Obx(
                () => SettingsNumber(
                  title: "字体粗细",
                  value: controller.danmuFontWeight.value,
                  min: 0,
                  max: 8,
                  step: 1,
                  displayValue:
                      ["极细", "很细", "细", "正常", "小粗", "偏粗", "粗", "很粗", "极粗"][controller.danmuFontWeight.value].toString(),
                  onChanged: (e) {
                    controller.setDanmuFontWeight(e);
                    updateDanmuOption(
                      danmakuController?.option.copyWith(
                        fontWeight: e,
                      ),
                    );
                  },
                ),
              ),
              AppStyle.divider,
              Obx(
                () => SettingsNumber(
                  title: "滚动速度",
                  subtitle: "弹幕持续时间(秒)，越小速度越快",
                  value: controller.danmuSpeed.toInt(),
                  min: 4,
                  max: 20,
                  onChanged: (e) {
                    controller.setDanmuSpeed(e.toDouble());
                    updateDanmuOption(
                      danmakuController?.option.copyWith(duration: e.toDouble()),
                    );
                  },
                ),
              ),
              AppStyle.divider,
              Obx(
                () => SettingsNumber(
                  title: "字体描边",
                  value: controller.danmuStrokeWidth.toInt(),
                  min: 0,
                  max: 10,
                  onChanged: (e) {
                    controller.setDanmuStrokeWidth(e.toDouble());
                    updateDanmuOption(
                      danmakuController?.option.copyWith(strokeWidth: e.toDouble()),
                    );
                  },
                ),
              ),
              AppStyle.divider,
              Obx(
                () => SettingsNumber(
                  title: "顶部边距",
                  subtitle: "曲面屏显示不全可设置此选项",
                  value: controller.danmuTopMargin.toInt(),
                  min: 0,
                  max: 48,
                  step: 4,
                  onChanged: (e) {
                    controller.setDanmuTopMargin(e.toDouble());
                  },
                ),
              ),
              AppStyle.divider,
              Obx(
                () => SettingsNumber(
                  title: "底部边距",
                  subtitle: "曲面屏显示不全可设置此选项",
                  value: controller.danmuBottomMargin.toInt(),
                  min: 0,
                  max: 48,
                  step: 4,
                  onChanged: (e) {
                    controller.setDanmuBottomMargin(e.toDouble());
                  },
                ),
              ),
              Visibility(
                visible: Platform.isWindows || Platform.isLinux || Platform.isMacOS,
                child: Obx(
                  () => SettingsSwitch(
                    title: "弹幕缩放补偿",
                    subtitle: '按弹幕区实际高度自动调整字号，即时生效',
                    value: controller.danmakuFontClamped.value,
                    onChanged: (e) {
                      // 播放器侧的弹幕层订阅了这个开关，切换当场重算字号
                      controller.setDanmakuFontClamped(e);
                    },
                  ),
                ),
              ),
              Obx(
                () => Visibility(
                  visible: controller.danmakuFontClamped.value,
                  child: SettingsNumber(
                    title: '放大窗口时的弹幕缩放强度',
                    subtitle: '范围：0~15，数值越大，弹幕字号放大越快',
                    value: controller.danmakuFontClampUpSens.value.toInt(),
                    min: 0,
                    max: 15,
                    onChanged: (e) {
                      controller.setDanmakuFontClampUpSens(e.toDouble());
                    },
                  ),
                ),
              ),
              Obx(
                () => Visibility(
                  visible: controller.danmakuFontClamped.value,
                  child: SettingsNumber(
                    title: '缩小窗口时的弹幕缩放强度',
                    subtitle: '范围：0~10，数值越大，弹幕字号缩小越快',
                    value: controller.danmakuFontClampDownSens.value.toInt(),
                    min: 0,
                    max: 10,
                    onChanged: (e) {
                      controller.setDanmakuFontClampDownSens(e.toDouble());
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        // 参数区跟随总开关：关闭去重时折叠，避免展示无效配置
        Obx(
          () => Visibility(
            visible: controller.danmakuMaskEnable.value,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SettingsSectionHeader("弹幕去重参数设置"),
                SettingsCard(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Obx(
                        () => SettingsNumber(
                          title: "去重窗口大小(秒)",
                          value: AppSettingsController.instance.danmuWindowMs.value,
                          step: 1,
                          max: 45,
                          min: 10,
                          onChanged: (e) {
                            AppSettingsController.instance.setDanmuWindowMs(e);
                          },
                        ),
                      ),
                      Obx(
                        () => SettingsSwitch(
                          value: AppSettingsController.instance.danmuTextNormalization.value,
                          title: "文本归一化",
                          onChanged: (e) {
                            AppSettingsController.instance.setDanmuTextNormalization(e);
                          },
                        ),
                      ),
                      Obx(
                        () => SettingsSwitch(
                          value: AppSettingsController.instance.danmakuMergeEnable.value,
                          title: "重复弹幕合并计数",
                          subtitle: "关掉则直接屏蔽重复弹幕（旧行为）",
                          onChanged: (e) {
                            AppSettingsController.instance.setDanmakuMergeEnable(e);
                          },
                        ),
                      ),
                      // 合并模式把所有重复都算进同一条、不看频控上限，频控参数与它互斥
                      Obx(
                        () => Visibility(
                          visible: !AppSettingsController.instance.danmakuMergeEnable.value,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SettingsSwitch(
                                value: AppSettingsController.instance.danmuFrequencyControl.value,
                                title: "弹幕显示频率",
                                onChanged: (e) {
                                  AppSettingsController.instance.setDanmuFrequencyControl(e);
                                },
                              ),
                              Visibility(
                                visible: AppSettingsController.instance.danmuFrequencyControl.value,
                                child: SettingsNumber(
                                  title: "显示频率(次)",
                                  value: AppSettingsController.instance.danmuMaxFrequency.value,
                                  step: 1,
                                  max: 10,
                                  min: 1,
                                  onChanged: (e) {
                                    AppSettingsController.instance.setDanmuMaxFrequency(e);
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void updateDanmuOption(DanmakuOption? option) {
    if (danmakuController == null || option == null) return;
    danmakuController!.updateOption(option);
  }
}
