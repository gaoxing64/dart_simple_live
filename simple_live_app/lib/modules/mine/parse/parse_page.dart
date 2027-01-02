import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/modules/mine/parse/parse_controller.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';

class ParsePage extends GetView<ParseController> {
  const ParsePage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return PrismPageScaffold(
      title: '链接解析',
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          BottomPadding.of(context, minimum: 20),
        ),
        children: [
          _buildInputCard(
            context: context,
            title: '直播间跳转',
            icon: Remix.play_circle_line,
            controller: controller.roomJumpToController,
            buttonLabel: '链接跳转',
            buttonIcon: Remix.play_circle_line,
            primary: true,
            onSubmit: controller.jumpToRoom,
          ),
          AppStyle.vGap12,
          _buildInputCard(
            context: context,
            title: '获取直链',
            icon: Remix.link,
            controller: controller.getUrlController,
            buttonLabel: '获取直链',
            buttonIcon: Remix.link,
            primary: false,
            onSubmit: controller.getPlayUrl,
          ),
          AppStyle.vGap16,
          SettingsCard(
            child: Padding(
              padding: AppStyle.edgeInsetsA16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Remix.information_line,
                        size: 18,
                        color: scheme.primary,
                      ),
                      AppStyle.hGap8,
                      Text(
                        '支持的链接格式',
                        style: AppTextStyle.subheadline.of(context, emphasized: true).copyWith(color: scheme.onSurface),
                      ),
                    ],
                  ),
                  AppStyle.vGap8,
                  SelectableText(
                    '''哔哩哔哩：
https://live.bilibili.com/xxxxx
https://b23.tv/xxxxx
虎牙直播：
https://www.huya.com/xxxxx
斗鱼直播：
https://www.douyu.com/xxxxx
https://www.douyu.com/topic/xxxx
抖音直播：
https://live.douyin.com/xxxxx
https://webcast.amemv.com/douyin/webcast/reflow/xxxxx
Twitch：
https://www.twitch.tv/xxxxx''',
                    style: AppTextStyle.caption1.of(context).copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.55,
                        ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputCard({
    required BuildContext context,
    required String title,
    required IconData icon,
    required TextEditingController controller,
    required String buttonLabel,
    required IconData buttonIcon,
    required bool primary,
    required ValueChanged<String> onSubmit,
  }) {
    final scheme = context.colorScheme;
    return SettingsCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: scheme.primary, size: 20),
                AppStyle.hGap8,
                Text(
                  title,
                  style: AppTextStyle.headline.of(context),
                ),
              ],
            ),
            AppStyle.vGap12,
            TextField(
              minLines: 2,
              maxLines: 3,
              controller: controller,
              autocorrect: false,
              autofillHints: const [AutofillHints.url],
              textInputAction: TextInputAction.go,
              decoration: InputDecoration(
                filled: true,
                fillColor: scheme.surfaceContainerHighest,
                hintText: '输入或粘贴哔哩哔哩直播/虎牙直播/斗鱼直播/抖音直播/Twitch的链接',
                border: const AppInputBorder(
                  borderSide: BorderSide.none,
                  borderRadius: AppRadius.md,
                ),
                enabledBorder: const AppInputBorder(
                  borderSide: BorderSide.none,
                  borderRadius: AppRadius.md,
                ),
                focusedBorder: AppInputBorder(
                  borderSide: BorderSide(color: scheme.primary, width: 1.5),
                  borderRadius: AppRadius.md,
                ),
              ),
              onSubmitted: onSubmit,
            ),
            AppStyle.vGap12,
            SizedBox(
              width: double.infinity,
              child: primary
                  ? FilledButton.icon(
                      onPressed: () {
                        FocusManager.instance.primaryFocus?.unfocus();
                        onSubmit(controller.text);
                      },
                      icon: Icon(buttonIcon, size: 18),
                      label: Text(buttonLabel),
                    )
                  : OutlinedButton.icon(
                      onPressed: () {
                        FocusManager.instance.primaryFocus?.unfocus();
                        onSubmit(controller.text);
                      },
                      icon: Icon(buttonIcon, size: 18),
                      label: Text(buttonLabel),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
