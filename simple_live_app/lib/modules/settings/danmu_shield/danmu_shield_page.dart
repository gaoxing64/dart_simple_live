import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/modules/settings/danmu_shield/danmu_shield_controller.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';

class DanmuShieldPage extends GetView<DanmuShieldController> {
  const DanmuShieldPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return PrismPageScaffold(
      title: "弹幕屏蔽",
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: AppStyle.edgeInsetsA12.copyWith(
          bottom: BottomPadding.of(context, minimum: 16),
        ),
        children: [
          SettingsCard(
            child: Padding(
              padding: AppStyle.edgeInsetsA16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller.textEditingController,
                          autocorrect: false,
                          textInputAction: TextInputAction.done,
                          decoration: const InputDecoration(
                            hintText: "请输入关键词或正则表达式",
                          ),
                          onSubmitted: (_) => controller.add(),
                        ),
                      ),
                      AppStyle.hGap8,
                      FilledButton(
                        onPressed: () {
                          AppHaptics.selection();
                          controller.add();
                        },
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(AppIcons.addRounded, size: 18),
                            SizedBox(width: 4),
                            Text("添加"),
                          ],
                        ),
                      ),
                    ],
                  ),
                  AppStyle.vGap8,
                  Text(
                    '以 "/" 开头和结尾将视作正则表达式，如 "/\\d+/" 表示屏蔽所有数字',
                    style: AppTextStyle.footnote.of(context).copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
          ),
          Obx(
            () => SettingsSectionHeader(
              "已添加 ${controller.settingsController.shieldList.length.humanizedCount(locale: 'zh_CN')} 个关键词（点击移除）",
            ),
          ),
          Obx(() {
            final list = controller.settingsController.shieldList;
            if (list.isEmpty) {
              return SettingsCard(
                child: Padding(
                  padding: AppStyle.edgeInsetsA24,
                  child: Text(
                    "暂未添加屏蔽关键词",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              );
            }
            return Wrap(
              runSpacing: 8,
              spacing: 8,
              children: list
                  .map(
                    (item) => PressSurface(
                      fill: scheme.surfaceContainerLow,
                      shape: AppShape.full,
                      onPressed: () {
                        AppHaptics.selection();
                        controller.remove(item);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppCorner.full),
                          border: Border.all(
                            color: scheme.outlineVariant.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                item,
                                style: AppTextStyle.subheadline.of(context).copyWith(
                                      color: scheme.onSurface,
                                    ),
                              ),
                            ),
                            AppStyle.hGap4,
                            GlyphIcon(
                              Glyphs.close,
                              size: 14,
                              color: scheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                  .toList(),
            );
          }),
        ],
      ),
    );
  }
}
