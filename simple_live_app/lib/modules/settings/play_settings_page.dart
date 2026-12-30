import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/app/utils/permission_handler.dart';
import 'package:simple_live_app/modules/live_room/player/recording_ui.dart';
import 'package:simple_live_app/routes/route_path.dart';
import 'package:simple_live_app/services/translation/chat_translation_models.dart';
import 'package:simple_live_app/services/recording/recording_models.dart';
import 'package:simple_live_app/services/recording/recording_storage.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/settings/settings_action.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';
import 'package:simple_live_app/widgets/settings/settings_menu.dart';
import 'package:simple_live_app/widgets/settings/settings_number.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';
import 'package:simple_live_app/widgets/settings/settings_switch.dart';

class PlaySettingsPage extends GetView<AppSettingsController> {
  const PlaySettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("直播间设置"),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          BottomPadding.of(context, minimum: 20),
        ),
        children: [
          const SettingsSectionHeader("播放器", topPadding: 8),
          SettingsCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Obx(
                  () => SettingsSwitch(
                    title: "硬件解码",
                    value: controller.hardwareDecode.value,
                    subtitle: "播放失败可尝试关闭此选项",
                    onChanged: (e) {
                      controller.setHardwareDecode(e);
                    },
                  ),
                ),
                if (Platform.isAndroid) AppStyle.divider,
                Obx(
                  () => Visibility(
                    visible: Platform.isAndroid,
                    child: SettingsSwitch(
                      title: "兼容模式",
                      subtitle: "若播放卡顿可尝试打开此选项",
                      value: controller.playerCompatMode.value,
                      onChanged: (e) {
                        controller.setPlayerCompatMode(e);
                      },
                    ),
                  ),
                ),
                AppStyle.divider,
                Obx(() => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SettingsSwitch(
                          title: "直播时移",
                          subtitle: "拖动进度条回看本次直播。下次打开直播流时生效",
                          value: controller.timeShiftEnabled.value,
                          onChanged: controller.setTimeShiftEnabled,
                        ),
                        if (controller.timeShiftEnabled.value) ...[
                          AppStyle.divider,
                          SettingsMenu<int>(
                            title: "最大回看时长",
                            subtitle: "实际时长取决于码率和可用缓存",
                            value: controller.timeShiftSeconds.value,
                            valueMap: {for (final s in AppSettingsController.timeShiftDurations) s: "$s 秒"},
                            onChanged: controller.setTimeShiftSeconds,
                          ),
                          AppStyle.divider,
                          SettingsMenu<int>(
                            title: "时移缓存预算",
                            subtitle: "仅使用内存，前向预读自动调整",
                            value: controller.timeShiftMiB.value,
                            valueMap: {for (final m in AppSettingsController.timeShiftBudgets) m: "$m MiB"},
                            onChanged: controller.setTimeShiftMiB,
                          ),
                        ],
                      ],
                    )),
                AppStyle.divider,
                Obx(
                  () => SettingsSwitch(
                    title: "系统媒体控制",
                    // 移动端这一项就是媒体通知本身：既是控制入口，也是 Android
                    // 前台服务的载体；切后台是否继续出声由下一项决定。
                    subtitle: Platform.isWindows || Platform.isLinux || Platform.isMacOS
                        ? "在系统媒体控件中显示播放控制与封面"
                        : controller.playerAutoPause.value
                            ? "在${Platform.isIOS ? "锁定屏幕与控制中心" : "通知栏与锁屏"}显示播放控制"
                            : "在${Platform.isIOS ? "锁定屏幕与控制中心" : "通知栏与锁屏"}显示播放控制，切到后台后继续播放",
                    value: controller.mediaControls.value,
                    onChanged: (e) {
                      onMediaControlsChanged(e);
                    },
                  ),
                ),
                AppStyle.divider,
                Obx(
                  () => SettingsSwitch(
                    title: "进入后台自动暂停",
                    subtitle: Platform.isWindows || Platform.isLinux || Platform.isMacOS
                        ? null
                        : "切到后台即暂停；开着媒体控制时仍可从${Platform.isIOS ? "锁定屏幕与控制中心" : "通知栏"}继续播放",
                    value: controller.playerAutoPause.value,
                    onChanged: (e) {
                      controller.setPlayerAutoPause(e);
                    },
                  ),
                ),
                AppStyle.divider,
                Obx(
                  () => SettingsMenu<int>(
                    title: "画面尺寸",
                    value: controller.scaleMode.value,
                    valueMap: const {
                      0: "适应",
                      1: "拉伸",
                      2: "铺满",
                      3: "16:9",
                      4: "4:3",
                    },
                    onChanged: (e) {
                      controller.setScaleMode(e);
                    },
                  ),
                ),
                AppStyle.divider,
                Obx(
                  () => SettingsSwitch(
                    title: "使用HTTPS链接",
                    subtitle: "将http链接替换为https",
                    value: controller.playerForceHttps.value,
                    onChanged: (e) {
                      controller.setPlayerForceHttps(e);
                    },
                  ),
                ),
                AppStyle.divider,
                Obx(
                  () => SettingsSwitch(
                      title: "抖音HLS流优先",
                      subtitle: "hls流可缓解部分直播间抖动问题,重启后生效",
                      value: controller.douyinHlsFirst.value,
                      onChanged: (e) {
                        controller.setDouyinHlsFirst(e);
                      }),
                ),
                AppStyle.divider,
                Obx(
                  () => SettingsSwitch(
                    title: "起播 CDN 优选",
                    subtitle: "按历史表现排序并在首帧后测速与补充候选，不会因卡顿自动换线",
                    value: controller.cdnStartupOptimize.value,
                    onChanged: (e) {
                      controller.setCdnStartupOptimize(e);
                    },
                  ),
                ),
                AppStyle.divider,
                Obx(
                  () => SettingsSwitch(
                    title: "卡顿时自动优选",
                    subtitle: "仅在连续缓冲满 10 秒或常规重试无效时尝试切换抖音 CDN，正常播放时不测速",
                    value: controller.cdnStallAutoOptimize.value,
                    onChanged: (e) {
                      controller.setCdnStallAutoOptimize(e);
                    },
                  ),
                ),
                AppStyle.divider,
                Obx(
                  () => SettingsSwitch(
                      title: "禁用滑动控制-音量/亮度",
                      value: controller.verticalDragLock.value,
                      onChanged: (e) {
                        controller.setVerticalDragLock(e);
                      }),
                ),
                AppStyle.divider,
                Obx(
                  () => SettingsNumber(
                    title: "最大音量",
                    subtitle: "允许把音量调到 100% 以上（mpv volume-max）",
                    value: controller.playerMaxVolume.value,
                    min: 100,
                    max: 130,
                    step: 10,
                    unit: "%",
                    onChanged: (e) {
                      controller.setPlayerMaxVolume(e);
                    },
                  ),
                ),
                AppStyle.divider,
                // 键盘控制的总开关、自定义开关与逐条改键都收进了独立页：这里十几行
                // 动作塞进播放设置会把整页撑得没法用，而且改键要弹录制框，本身就该
                // 有自己的家。
                SettingsAction(
                  title: "键盘控制",
                  subtitle: "总开关 / 自定义键位 / 恢复默认",
                  onTap: () => Get.toNamed(RoutePath.kSettingsShortcuts),
                ),
                AppStyle.divider,
                SettingsAction(
                  title: "播放器布局",
                  subtitle: "按场景自定义控制项与排列顺序",
                  onTap: () => Get.toNamed(RoutePath.kSettingsPlayerLayout),
                ),
                AppStyle.divider,
                Obx(
                  () => SettingsMenu<String>(
                    title: "统计信息后端",
                    value: controller.osdBackend.value,
                    valueMap: const {
                      "app": "应用自绘（推荐）",
                      "mpv": "mpv 内置统计面板",
                    },
                    onChanged: (e) {
                      controller.setOSDBackend(e);
                    },
                  ),
                ),
              ],
            ),
          ),
          const SettingsSectionHeader("直播间"),
          SettingsCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Obx(
                  () => SettingsSwitch(
                    title: "进入直播间自动全屏",
                    value: controller.autoFullScreen.value,
                    onChanged: (e) {
                      controller.setAutoFullScreen(e);
                    },
                  ),
                ),
                AppStyle.divider,
                Obx(
                  () => Visibility(
                    visible: Platform.isAndroid,
                    child: SettingsSwitch(
                      title: "进入小窗隐藏弹幕",
                      value: controller.pipHideDanmu.value,
                      onChanged: (e) {
                        controller.setPIPHideDanmu(e);
                      },
                    ),
                  ),
                ),
                AppStyle.divider,
                Obx(
                  () => Visibility(
                    visible: !(Platform.isAndroid || Platform.isIOS),
                    child: SettingsSwitch(
                      title: "小窗锁定画面比例",
                      value: controller.pipLockAspect.value,
                      onChanged: (e) {
                        controller.setPipLockAspect(e);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SettingsSectionHeader("清晰度"),
          SettingsCard(
            child: Column(
              children: [
                Obx(
                  () => SettingsMenu<int>(
                    title: "默认清晰度",
                    value: controller.qualityLevel.value,
                    valueMap: const {
                      0: "最低",
                      1: "中等",
                      2: "最高",
                    },
                    onChanged: (e) {
                      controller.setQualityLevel(e);
                    },
                  ),
                ),
                AppStyle.divider,
                Obx(
                  () => SettingsMenu<int>(
                    title: "数据网络清晰度",
                    value: controller.qualityLevelCellular.value,
                    valueMap: const {
                      0: "最低",
                      1: "中等",
                      2: "最高",
                    },
                    onChanged: (e) {
                      controller.setQualityLevelCellular(e);
                    },
                  ),
                ),
              ],
            ),
          ),
          const SettingsSectionHeader("直播录制"),
          SettingsCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("录制内容", style: Theme.of(context).textTheme.bodyLarge),
                      Obx(
                        () => RecordingContentDropdown(
                          value: RecordingContentMode.fromStorageValue(controller.recordingContentMode.value),
                          allowReset: true,
                          onChanged: (mode) => controller.setRecordingContentMode(mode?.storageValue),
                        ),
                      ),
                      Text(
                        "下次录制生效，当前任务的弹幕格式保持不变",
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                AppStyle.divider,
                Obx(
                  () {
                    final customDir = controller.recordingDirectory.value;
                    return SettingsAction(
                      title: "保存位置",
                      subtitle: customDir.isEmpty ? "默认目录（点此修改）" : customDir,
                      onTap: () async {
                        final picked = await FilePicker.getDirectoryPath(dialogTitle: "选择录像保存目录");
                        if (picked == null || picked.isEmpty) return;
                        final check = await RecordingStorage().ensureDirectoryWritableWithPermission(
                          picked,
                          requestPermission: Platform.isAndroid ? Utils.checkStorgePermission : null,
                        );
                        if (!check.ok) {
                          if (!check.permissionDenied) {
                            SmartDialog.showToast(check.error ?? "所选目录不可写");
                          }
                          return;
                        }
                        controller.setRecordingDirectory(picked);
                        SmartDialog.showToast("已更新录像保存位置");
                      },
                    );
                  },
                ),
                Obx(
                  () => Visibility(
                    visible: controller.recordingDirectory.value.isNotEmpty,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppStyle.divider,
                        SettingsAction(
                          title: "恢复默认保存位置",
                          onTap: () {
                            controller.setRecordingDirectory("");
                            SmartDialog.showToast("已恢复默认保存位置");
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                AppStyle.divider,
                SettingsAction(
                  title: "已保存录像",
                  subtitle: Platform.isAndroid || Platform.isIOS ? "导出或分享已保存的视频与 XML" : "打开录像目录或用外部播放器观看",
                  onTap: () => showRecordingsSheet(),
                ),
              ],
            ),
          ),
          const SettingsSectionHeader("聊天区"),
          SettingsCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Obx(
                  () => SettingsNumber(
                    title: "文字大小",
                    value: controller.chatTextSize.value.toInt(),
                    min: 8,
                    max: 36,
                    onChanged: (e) {
                      controller.setChatTextSize(e.toDouble());
                    },
                  ),
                ),
                AppStyle.divider,
                Obx(
                  () => SettingsNumber(
                    title: "上下间隔",
                    value: controller.chatTextGap.value.toInt(),
                    min: 0,
                    max: 12,
                    onChanged: (e) {
                      controller.setChatTextGap(e.toDouble());
                    },
                  ),
                ),
              ],
            ),
          ),
          const SettingsSectionHeader("聊天区翻译"),
          SettingsCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Obx(
                  () => SettingsSwitch(
                    title: "聊天区自动翻译",
                    subtitle: "使用哔哩哔哩 Index-Translate 免费接口自动翻译聊天消息",
                    value: controller.chatTranslateEnabled.value,
                    onChanged: controller.setChatTranslateEnabled,
                  ),
                ),
                Obx(
                  () => Visibility(
                    visible: controller.chatTranslateEnabled.value,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppStyle.divider,
                        SettingsMenu<int>(
                          title: "自动翻译平台",
                          value: controller.chatTranslateScope.value,
                          valueMap: ChatTranslateScope.menuMap,
                          onChanged: controller.setChatTranslateScope,
                        ),
                      ],
                    ),
                  ),
                ),
                AppStyle.divider,
                Obx(
                  () => SettingsMenu<String>(
                    title: "目标语言",
                    value: controller.chatTranslateTargetLang.value,
                    valueMap: ChatTranslationLanguage.menuMap,
                    onChanged: controller.setChatTranslateTargetLang,
                  ),
                ),
                AppStyle.divider,
                Obx(
                  () => SettingsMenu<int>(
                    title: "译文展示",
                    value: controller.chatTranslateDisplayMode.value,
                    valueMap: ChatTranslateDisplayMode.menuMap,
                    onChanged: controller.setChatTranslateDisplayMode,
                  ),
                ),
                AppStyle.divider,
                Obx(
                  () => SettingsMenu<String>(
                    title: "翻译模型",
                    value: controller.chatTranslateModel.value,
                    valueMap: IndexTranslateModel.menuMap,
                    onChanged: controller.setChatTranslateModel,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 打开「系统媒体控制」时补一次通知权限（Android 13+ 缺它就看不见那条媒体通知）。
  ///
  /// 被拒不把开关打回去：播放与后台出声并不依赖通知权限（前台服务与音频焦点是
  /// 另一回事），缺的只是通知栏里那个控制入口。为此回滚开关反而让人以为没生效。
  Future<void> onMediaControlsChanged(bool e) async {
    controller.setMediaControls(e);
    if (!e || !Platform.isAndroid) {
      return;
    }
    try {
      final result = await Permission.notification.request();
      if (result.isPermanentlyDenied) {
        SmartDialog.showToast("通知权限已被拒绝，请在系统设置里为 Golive 打开通知");
      } else if (!result.isGranted) {
        SmartDialog.showToast("未授予通知权限：播放继续，但通知栏里没有控制入口");
      }
    } catch (error) {
      Log.logPrint(error);
    }
  }
}
