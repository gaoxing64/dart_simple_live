import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/modules/settings/appstyle_settings/appstyle_setting_controller.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/m3e_loading_indicator.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';
import 'package:simple_live_app/widgets/settings/settings_menu.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';
import 'package:simple_live_app/widgets/settings/settings_switch.dart';

class AppStyleSettingPage extends GetView<AppStyleSettingController> {
  const AppStyleSettingPage({super.key});

  static const List<Color> _presetColors = <Color>[
    Color(0xffEF5350),
    Color(0xff3498db),
    Color(0xffF06292),
    Color(0xff9575CD),
    Color(0xff26C6DA),
    Color(0xff26A69A),
    Color(0xffFFF176),
    Color(0xffFF9800),
  ];

  Widget trailingBuild({required Widget widget}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: "重置为默认字体",
          child: IconButton(
            onPressed: controller.fontReset,
            icon: const Icon(Icons.settings_backup_restore_outlined),
          ),
        ),
        AppStyle.hGap4,
        Visibility(
          visible: controller.fontState.value == DownloadState.downloaded,
          child: Tooltip(
            message: "删除字体",
            child: IconButton(
              onPressed: controller.fontDelete,
              icon: const Icon(Icons.delete_outline_outlined),
            ),
          ),
        ),
        Visibility(
          visible: controller.fontState.value == DownloadState.downloaded,
          child: AppStyle.hGap4,
        ),
        widget,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text("外观设置"),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          BottomPadding.of(context, minimum: 20),
        ),
        children: [
          const SettingsSectionHeader("显示主题", topPadding: 8),
          SettingsCard(
            child: Padding(
              padding: AppStyle.edgeInsetsA12,
              child: Obx(
                () => SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment<int>(
                      value: 0,
                      icon: Icon(Icons.brightness_auto_rounded, size: 18),
                      label: Text("跟随系统"),
                    ),
                    ButtonSegment<int>(
                      value: 1,
                      icon: Icon(Icons.light_mode_rounded, size: 18),
                      label: Text("浅色模式"),
                    ),
                    ButtonSegment<int>(
                      value: 2,
                      icon: Icon(Icons.dark_mode_rounded, size: 18),
                      label: Text("深色模式"),
                    ),
                  ],
                  selected: {AppSettingsController.instance.themeModeIndex},
                  onSelectionChanged: (selection) {
                    if (selection.isEmpty) return;
                    M3EHaptics.selection();
                    controller.setTheme(selection.first);
                  },
                ),
              ),
            ),
          ),
          const SettingsSectionHeader("导航栏", topPadding: 20),
          SettingsCard(
            child: Obx(() {
              final settings = AppSettingsController.instance;
              return SettingsSwitch(
                title: "悬浮导航栏",
                value: settings.navBarStyle.value == 1,
                onChanged: (e) => settings.setNavBarStyle(e ? 1 : 0),
              );
            }),
          ),
          const SettingsSectionHeader("主题颜色", topPadding: 20),
          SettingsCard(
            child: Obx(
              () => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SettingsSwitch(
                    value: controller.isDynamic.value,
                    title: "动态取色",
                    onChanged: (e) {
                      controller.setIsDynamic(e);
                      Get.forceAppUpdate();
                    },
                  ),
                  if (!controller.isDynamic.value) ...[
                    AppStyle.divider,
                    Padding(
                      padding: AppStyle.edgeInsetsA16,
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: _presetColors.map((swatchColor) {
                          final selected = controller.styleColor.value == swatchColor.v;
                          final swatchScheme = ColorScheme.fromSeed(
                            seedColor: swatchColor,
                            brightness: Theme.of(context).brightness,
                            dynamicSchemeVariant: DynamicSchemeVariant.expressive,
                          );
                          return Tooltip(
                            message: "使用此主题色",
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                M3EHaptics.selection();
                                controller.setStyleColor(swatchColor.v);
                                Get.forceAppUpdate();
                              },
                              child: AnimatedScale(
                                scale: selected ? 1.08 : 1.0,
                                duration: M3EMotion.durationOf(context, M3EMotion.fast),
                                curve: M3EMotion.emphasizedDecelerate,
                                child: AnimatedContainer(
                                  duration: M3EMotion.durationOf(context, M3EMotion.fast),
                                  width: 48,
                                  height: 48,
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: selected ? scheme.primary : scheme.outlineVariant.withValues(alpha: 0.6),
                                      width: selected ? 2.5 : 1,
                                    ),
                                  ),
                                  child: ClipOval(
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        Column(
                                          children: [
                                            Expanded(child: ColoredBox(color: swatchColor)),
                                            Expanded(
                                              child: Row(
                                                children: [
                                                  Expanded(
                                                    child: ColoredBox(color: swatchScheme.secondaryContainer),
                                                  ),
                                                  Expanded(
                                                    child: ColoredBox(color: swatchScheme.tertiaryContainer),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (selected)
                                          Center(
                                            child: Container(
                                              width: 22,
                                              height: 22,
                                              decoration: BoxDecoration(
                                                color: scheme.primary,
                                                shape: BoxShape.circle,
                                              ),
                                              child: Icon(
                                                Icons.check_rounded,
                                                size: 14,
                                                color: scheme.onPrimary,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SettingsSectionHeader("字体设置", topPadding: 20),
          SettingsCard(
            child: Obx(
              () => SettingsMenu(
                title: controller.curFontModel.value!.name,
                value: controller.curFontModel.value!,
                valueMap: controller.fontMap,
                onChanged: (e) {
                  controller.onFontSelected(e);
                },
                trailing: Obx(() {
                  switch (controller.fontState.value) {
                    case DownloadState.notDownloaded:
                      return trailingBuild(
                        widget: Tooltip(
                          message: "下载字体",
                          child: IconButton(
                            icon: const Icon(Icons.download_outlined),
                            onPressed: () => controller.downloadFont(),
                          ),
                        ),
                      );

                    case DownloadState.downloading:
                      return trailingBuild(
                        widget: const Padding(
                          padding: EdgeInsets.all(10),
                          child: M3ELoadingIndicator(size: 20),
                        ),
                      );
                    case DownloadState.downloaded:
                      return trailingBuild(
                        widget: Tooltip(
                          message: "应用字体",
                          child: IconButton(
                            icon: const Icon(Icons.check_circle_outline_outlined),
                            onPressed: () => controller.changeFontFamily(),
                          ),
                        ),
                      );
                  }
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

extension ColorExt on Color {
  static int _floatToInt8(double x) {
    return (x * 255.0).round() & 0xff;
  }

  int get v => _floatToInt8(a) << 24 | _floatToInt8(r) << 16 | _floatToInt8(g) << 8 | _floatToInt8(b) << 0;
}
