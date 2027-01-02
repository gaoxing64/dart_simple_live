import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/modules/settings/appstyle_settings/appstyle_setting_controller.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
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

  Widget _buildFontTrailing(BuildContext context, {required Widget action}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: '重置为默认字体',
          onPressed: controller.fontReset,
          icon: const Icon(AppIcons.restore, size: 20),
        ),
        if (controller.fontState.value == DownloadState.downloaded) ...[
          AppStyle.hGap4,
          IconButton(
            tooltip: '删除字体',
            onPressed: controller.fontDelete,
            icon: const Icon(AppIcons.delete, size: 20),
          ),
        ],
        AppStyle.hGap4,
        action,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return PrismPageScaffold(
      title: '外观设置',
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          BottomPadding.of(context, minimum: 20),
        ),
        children: [
          const SettingsSectionHeader('显示主题', topPadding: 8),
          SettingsCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              child: Obx(
                () => SegmentedControl<int>(
                  segments: const [
                    (0, '跟随系统'),
                    (1, '浅色模式'),
                    (2, '深色模式'),
                  ],
                  value: AppSettingsController.instance.themeModeIndex,
                  onChanged: (next) {
                    AppHaptics.selection();
                    controller.setTheme(next);
                  },
                ),
              ),
            ),
          ),
          const SettingsSectionHeader('液态玻璃效果', topPadding: 20),
          SettingsCard(
            child: Obx(() {
              final level = controller.liquidGlassLevel.value;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
                    child: SegmentedControl<LiquidGlassLevel>(
                      segments: const [
                        (LiquidGlassLevel.off, '关闭'),
                        (LiquidGlassLevel.standard, '通透'),
                        (LiquidGlassLevel.ultra, '极致'),
                      ],
                      value: level,
                      onChanged: (next) {
                        AppHaptics.selection();
                        controller.setLiquidGlassLevel(next);
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: Text(
                      level.description,
                      style: AppTextStyle.caption1.of(context).copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                ],
              );
            }),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: Text(
              '仅保存在本机，不会随配置导出或云同步跨设备覆盖。',
              style: AppTextStyle.caption2.of(context).copyWith(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.78),
                  ),
            ),
          ),
          const SettingsSectionHeader('主题配色', topPadding: 20),
          SettingsCard(
            child: Obx(() {
              final curStyle = controller.colorStyle.value;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SettingsSwitch(
                    value: controller.isDynamic.value,
                    title: '动态取色（莫奈取色）',
                    subtitle: '读取系统主色并结合下方配色风格生成整套色板',
                    onChanged: (e) {
                      controller.setIsDynamic(e);
                    },
                  ),
                  const Padding(
                    padding: EdgeInsets.only(left: 16),
                    child: Divider(height: 1, thickness: 0.5),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 10),
                          child: Text(
                            '配色风格',
                            style: AppTextStyle.caption1.of(context).copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                          ),
                        ),
                        SegmentedControl<ColorStyle>(
                          segments: [
                            for (final style in ColorStyle.values) (style, style.label),
                          ],
                          value: curStyle,
                          onChanged: (next) {
                            AppHaptics.selection();
                            controller.setColorStyle(next);
                          },
                        ),
                      ],
                    ),
                  ),
                  if (!controller.isDynamic.value) ...[
                    const Padding(
                      padding: EdgeInsets.only(left: 16),
                      child: Divider(height: 1, thickness: 0.5),
                    ),
                    Padding(
                      padding: AppStyle.edgeInsetsA16,
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: _presetColors.map((swatchColor) {
                          final selected = controller.styleColor.value == swatchColor.v;
                          final swatchScheme = ColorScheme.fromSeed(
                            seedColor: swatchColor,
                            brightness: scheme.brightness,
                            style: curStyle,
                          );
                          return Tooltip(
                            message: '使用此主题色',
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                AppHaptics.selection();
                                controller.setStyleColor(swatchColor.v);
                              },
                              child: AnimatedScale(
                                scale: selected ? 1.08 : 1.0,
                                duration: context.motionDuration(
                                  const Duration(milliseconds: 180),
                                ),
                                curve: Easing.emphasizedDecelerate,
                                child: AnimatedContainer(
                                  duration: context.motionDuration(
                                    const Duration(milliseconds: 180),
                                  ),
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
                                          crossAxisAlignment: CrossAxisAlignment.stretch,
                                          children: [
                                            Expanded(
                                              child: ColoredBox(
                                                color: swatchScheme.primary,
                                              ),
                                            ),
                                            Expanded(
                                              child: Row(
                                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                                children: [
                                                  Expanded(
                                                    child: ColoredBox(
                                                      color: swatchScheme.secondaryContainer,
                                                    ),
                                                  ),
                                                  Expanded(
                                                    child: ColoredBox(
                                                      color: swatchScheme.tertiaryContainer,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (selected)
                                          Center(
                                            child: DecoratedBox(
                                              decoration: ShapeDecoration(
                                                color: scheme.primary,
                                                shape: AppShape.circle,
                                              ),
                                              child: SizedBox.square(
                                                dimension: 22,
                                                child: Center(
                                                  child: GlyphIcon(
                                                    Glyphs.check,
                                                    size: 13,
                                                    color: scheme.onPrimary,
                                                  ),
                                                ),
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
              );
            }),
          ),
          const SettingsSectionHeader('导航栏', topPadding: 20),
          SettingsCard(
            child: Obx(() {
              final settings = AppSettingsController.instance;
              return SettingsSwitch(
                title: '悬浮导航栏',
                subtitle: '开启后使用可拖拽液态玻璃胶囊底栏',
                value: settings.navBarStyle.value == 1,
                onChanged: (e) => settings.setNavBarStyle(e ? 1 : 0),
              );
            }),
          ),
          const SettingsSectionHeader('字体设置', topPadding: 20),
          SettingsCard(
            child: Obx(
              () => SettingsMenu(
                title: controller.curFontModel.value?.name ?? '默认字体',
                value: controller.curFontModel.value!,
                valueMap: controller.fontMap,
                onChanged: (e) {
                  controller.onFontSelected(e);
                },
                trailing: Obx(() {
                  switch (controller.fontState.value) {
                    case DownloadState.notDownloaded:
                      return _buildFontTrailing(
                        context,
                        action: IconButton(
                          tooltip: '下载字体',
                          icon: const Icon(AppIcons.download, size: 20),
                          onPressed: () => controller.downloadFont(),
                        ),
                      );
                    case DownloadState.downloading:
                      return _buildFontTrailing(
                        context,
                        action: const Padding(
                          padding: EdgeInsets.all(10),
                          child: ActivityIndicator(size: 18),
                        ),
                      );
                    case DownloadState.downloaded:
                      return _buildFontTrailing(
                        context,
                        action: IconButton(
                          tooltip: '应用字体',
                          icon: const Icon(AppIcons.checkCircle, size: 20),
                          onPressed: () => controller.changeFontFamily(),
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
