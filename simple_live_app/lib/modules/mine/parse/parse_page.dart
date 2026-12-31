import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/modules/mine/parse/parse_controller.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';

class ParsePage extends GetView<ParseController> {
  const ParsePage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text("链接解析"),
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          BottomPadding.of(context, minimum: 20),
        ),
        children: [
          _buildExpandCard(
            context: context,
            title: "直播间跳转",
            icon: Remix.play_circle_line,
            controller: controller.roomJumpToController,
            buttonLabel: "链接跳转",
            buttonIcon: Remix.play_circle_line,
            primary: true,
            onSubmit: controller.jumpToRoom,
          ),
          AppStyle.vGap12,
          _buildExpandCard(
            context: context,
            title: "获取直链",
            icon: Remix.link,
            controller: controller.getUrlController,
            buttonLabel: "获取直链",
            buttonIcon: Remix.link,
            primary: false,
            onSubmit: controller.getPlayUrl,
          ),
          AppStyle.vGap16,
          Container(
            padding: AppStyle.edgeInsetsA16,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: M3EShape.radiusLargeIncreased,
              border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Remix.information_line, size: 18, color: scheme.primary),
                    AppStyle.hGap8,
                    Text(
                      "支持的链接格式",
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: scheme.onSurface,
                          ),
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
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.55,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExpandCard({
    required BuildContext context,
    required String title,
    required IconData icon,
    required TextEditingController controller,
    required String buttonLabel,
    required IconData buttonIcon,
    required bool primary,
    required ValueChanged<String> onSubmit,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return SettingsCard(
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          leading: Icon(icon, color: scheme.primary),
          title: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          initiallyExpanded: true,
          children: [
            TextField(
              minLines: 2,
              maxLines: 3,
              controller: controller,
              autocorrect: false,
              autofillHints: const [AutofillHints.url],
              textInputAction: TextInputAction.go,
              decoration: const InputDecoration(
                hintText: "输入或粘贴哔哩哔哩直播/虎牙直播/斗鱼直播/抖音直播/Twitch的链接",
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
                  : FilledButton.tonalIcon(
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
