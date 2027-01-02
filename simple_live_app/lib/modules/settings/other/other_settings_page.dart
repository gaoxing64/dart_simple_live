import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/modules/settings/other/other_settings_controller.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';
import 'package:simple_live_app/widgets/settings/settings_menu.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';
import 'package:simple_live_app/widgets/settings/settings_switch.dart';
import 'package:url_launcher/url_launcher_string.dart';

class OtherSettingsPage extends GetView<OtherSettingsController> {
  const OtherSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PrismPageScaffold(
      title: "其他设置",
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          BottomPadding.of(context, minimum: 20),
        ),
        children: [
          SettingsCard(
            child: Padding(
              padding: AppStyle.edgeInsetsA12,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton(
                    onPressed: controller.exportConfig,
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Remix.export_line, size: 18),
                        SizedBox(width: 6),
                        Text("导出配置", maxLines: 1, softWrap: false),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: controller.importConfig,
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Remix.import_line, size: 18),
                        SizedBox(width: 6),
                        Text("导入配置", maxLines: 1, softWrap: false),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: controller.resetDefaultConfig,
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Remix.restart_line, size: 18),
                        SizedBox(width: 6),
                        Text("重置配置", maxLines: 1, softWrap: false),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SettingsSectionHeader("播放器高级设置"),
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: AppStyle.edgeInsetsA12,
            decoration: BoxDecoration(
              color: context.colorScheme.tertiaryContainer.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(AppCorner.md),
            ),
            child: Text.rich(
              TextSpan(
                text: "请勿随意修改以下设置，除非你知道自己在做什么。\n在修改以下设置前，你应该先查阅 ",
                children: [
                  WidgetSpan(
                    alignment: PlaceholderAlignment.baseline,
                    baseline: TextBaseline.alphabetic,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        launchUrlString(
                          "https://mpv.io/manual/stable/#video-output-drivers",
                          mode: LaunchMode.externalApplication,
                        );
                      },
                      child: Text(
                        "MPV 的文档",
                        style: TextStyle(
                          color: context.colorScheme.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              style: TextStyle(
                fontSize: 12,
                color: context.colorScheme.onTertiaryContainer,
                height: 1.45,
              ),
            ),
          ),
          SettingsCard(
            child: Column(
              children: [
                Obx(
                  () => SettingsSwitch(
                    value: AppSettingsController.instance.customPlayerOutput.value,
                    title: "自定义输出驱动与硬件加速",
                    onChanged: (e) {
                      AppSettingsController.instance.setCustomPlayerOutput(e);
                    },
                  ),
                ),
                AppStyle.divider,
                Obx(
                  () => SettingsMenu(
                    title: "视频输出驱动(--vo)",
                    value: AppSettingsController.instance.videoOutputDriver.value,
                    valueMap: controller.videoOutputDrivers,
                    onChanged: (e) {
                      AppSettingsController.instance.setVideoOutputDriver(e);
                    },
                  ),
                ),
                AppStyle.divider,
                Obx(
                  () => SettingsMenu(
                    title: "音频输出驱动(--ao)",
                    value: AppSettingsController.instance.audioOutputDriver.value,
                    valueMap: controller.audioOutputDrivers,
                    onChanged: (e) {
                      AppSettingsController.instance.setAudioOutputDriver(e);
                    },
                  ),
                ),
                AppStyle.divider,
                Obx(
                  () => SettingsMenu(
                    title: "硬件解码器(--hwdec)",
                    value: AppSettingsController.instance.videoHardwareDecoder.value,
                    valueMap: controller.hardwareDecoder,
                    onChanged: (e) {
                      AppSettingsController.instance.setVideoHardwareDecoder(e);
                    },
                  ),
                ),
                Obx(
                  () => SettingsSwitch(
                    value: AppSettingsController.instance.videoDoubleBuffering.value,
                    title: "自定义开启双重缓存",
                    onChanged: (e) {
                      AppSettingsController.instance.setVideoDoubleBuffering(e);
                    },
                  ),
                ),
                if (Platform.isWindows) AppStyle.divider,
                if (Platform.isWindows)
                  Obx(
                    () => SettingsSwitch(
                      value: AppSettingsController.instance.enableRtxVsr.value,
                      title: "NVIDIA RTX VSR",
                      subtitle: "N卡视频超分增强",
                      onChanged: (e) async {
                        if (e) {
                          final confirm = await Utils.showAlertDialog(
                            "开启前请注意以下事项与硬件要求：\n\n"
                            "1. 硬件限制：支持 NVIDIA GeForce RTX 20 / 30 / 40 系列及更新显卡，显卡驱动版本需在 545.84 以上。旧款 GTX 系列不受支持。\n\n"
                            "2. 前置配置：开启前必须在【NVIDIA 控制面板】或【NVIDIA App】中开启【RTX 视频增强 - 超分辨率 (RTX Video Enhancements - Super Resolution)】。\n\n"
                            "3. 功耗说明：开启后播放低分辨率直播流时将占用显卡 Tensor Core，显卡功耗与发热量会有所增加（可根据需要调整超分等级，建议 1~2 级或自动）。\n\n"
                            "4. 自动处理：当直播源原生分辨率等于或大于显示分辨率时（如 4K 屏播放 4K 直播），显卡驱动会自动 Pass-through（跳过超分），不会二次放大。",
                            title: "NVIDIA RTX VSR 功能说明",
                            confirm: "确认开启",
                          );
                          if (confirm) {
                            AppSettingsController.instance.setEnableRtxVsr(true);
                          }
                        } else {
                          AppSettingsController.instance.setEnableRtxVsr(false);
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
          Visibility(
            visible: Platform.isWindows || Platform.isLinux || Platform.isMacOS,
            child: const SettingsSectionHeader("窗口管理"),
          ),
          Visibility(
            visible: Platform.isWindows || Platform.isLinux || Platform.isMacOS,
            child: SettingsCard(
              child: Column(
                children: [
                  Obx(
                    () => SettingsSwitch(
                      value: AppSettingsController.instance.windowMaxAuto.value,
                      title: "记忆窗口最大化",
                      subtitle: "测试性功能,副屏可能存在未知问题",
                      onChanged: controller.setWindowMaxAuto,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SettingsSectionHeader("日志记录"),
          SettingsCard(
            child: Column(
              children: [
                Obx(
                  () => SettingsSwitch(
                    value: AppSettingsController.instance.logEnable.value,
                    title: "开启日志记录",
                    subtitle: "开启后将记录调试日志，可以将日志文件提供给开发者用于排查问题",
                    onChanged: controller.setLogEnable,
                  ),
                ),
                Visibility(
                  visible: Platform.isAndroid,
                  child: Obx(
                    () => SettingsSwitch(
                      value: AppSettingsController.instance.firebaseEnable.value,
                      title: "匿名统计与崩溃报告",
                      subtitle: "默认关闭；开启后将上报页面访问统计与已脱敏的崩溃堆栈（不含账号 Cookie）",
                      onChanged: controller.setFirebaseEnable,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SettingsSectionHeader(
            "日志列表",
            trailing: TextButton(
              onPressed: () {
                controller.cleanLog();
              },
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(AppIcons.clearAllRounded, size: 18),
                  SizedBox(width: 4),
                  Text("清空日志", maxLines: 1, softWrap: false),
                ],
              ),
            ),
          ),
          SettingsCard(
            child: SizedBox(
              height: 300,
              child: Obx(
                () => ListView.separated(
                  padding: EdgeInsets.zero,
                  itemCount: controller.logFiles.length,
                  separatorBuilder: (context, index) => AppStyle.divider,
                  itemBuilder: (context, index) {
                    var item = controller.logFiles[index];
                    return ListRow(
                      padding: AppStyle.edgeInsetsL12.copyWith(right: 4, top: 8, bottom: 8),
                      title: Text(item.name),
                      subtitle: Text(Utils.parseFileSize(item.size)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!Platform.isLinux)
                            IconButton(
                              tooltip: "分享日志文件",
                              onPressed: () {
                                controller.shareLogFile(item);
                              },
                              icon: const Icon(AppIcons.share),
                            ),
                          IconButton(
                            tooltip: "保存日志文件",
                            onPressed: () {
                              controller.saveLogFile(item);
                            },
                            icon: const Icon(AppIcons.save),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
