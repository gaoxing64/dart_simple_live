import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/modules/sync/remote_sync/room/remote_sync_room_controller.dart';
import 'package:simple_live_app/services/signalr_service.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';

class RemoteSyncRoomPage extends GetView<RemoteSyncRoomController> {
  const RemoteSyncRoomPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return PrismPageScaffold(
      title: "数据同步",
      actions: [
        Padding(
          padding: AppStyle.edgeInsetsH12,
          child: StreamBuilder<SignalRConnectionState>(
            stream: controller.signalR.stateStream,
            builder: (context, snapshot) {
              if (snapshot.hasData) {
                switch (snapshot.data) {
                  case SignalRConnectionState.connected:
                    return Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppPalette.green,
                            shape: BoxShape.circle,
                          ),
                        ),
                        AppStyle.hGap8,
                        const Text(
                          '已连接',
                          style: TextStyle(fontSize: 14),
                        ),
                      ],
                    );
                  case SignalRConnectionState.disconnected:
                    return Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppPalette.red,
                            shape: BoxShape.circle,
                          ),
                        ),
                        AppStyle.hGap8,
                        const Text(
                          '断开连接',
                          style: TextStyle(fontSize: 14),
                        ),
                      ],
                    );
                  default:
                    return const Row(
                      children: [
                        ActivityIndicator(size: 16),
                        AppStyle.hGap4,
                        Text(
                          '连接中',
                          style: TextStyle(fontSize: 14),
                        ),
                      ],
                    );
                }
              }
              return const SizedBox();
            },
          ),
        ),
      ],
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          BottomPadding.of(context, minimum: 20),
        ),
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: AppStyle.edgeInsetsA12,
            decoration: BoxDecoration(
              color: scheme.tertiaryContainer.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(AppCorner.md),
            ),
            child: Text(
              "提示：远程房间同步经由第三方中转服务器传输，未启用端到端加密，仅建议同步关注、历史与屏蔽词等非账号数据。",
              style: TextStyle(
                fontSize: 12,
                color: scheme.onTertiaryContainer,
                height: 1.4,
              ),
            ),
          ),
          Visibility(
            visible: controller.roomId.isEmpty,
            child: SettingsCard(
              child: ListRow(
                leading: const Icon(Remix.timer_line),
                title: Obx(
                  () => Text(
                    "${controller.countDown.value} 秒后房间将会自动关闭",
                    style: const TextStyle(fontSize: 14, fontFeatures: kTabularFigures),
                  ),
                ),
              ),
            ),
          ),
          const SettingsSectionHeader("房间号"),
          SettingsCard(
            child: Obx(
              () => ListRow(
                padding: AppStyle.edgeInsetsL12.copyWith(top: 10, bottom: 10),
                title: SelectableText(
                  controller.currentRoomId.value,
                  style: AppTextStyle.title2.of(context),
                ),
                trailing: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: "复制房间号",
                      icon: const Icon(AppIcons.copy, size: 20),
                      onPressed: () {
                        Utils.copyToClipboard(controller.currentRoomId.value);
                      },
                    ),
                    IconButton(
                      tooltip: "显示二维码",
                      icon: const Icon(AppIcons.qrCode, size: 20),
                      onPressed: () {
                        controller.showQRInfo();
                      },
                    ),
                    AppStyle.hGap4,
                  ],
                ),
              ),
            ),
          ),
          const SettingsSectionHeader("同步数据至其他设备"),
          SettingsCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PressSurface(
                  fill: AppPalette.transparent,
                  shape: AppShape.none,
                  onPressed: controller.syncFollow,
                  child: const ListRow(
                    leading: Icon(Remix.heart_line),
                    title: Text("发送关注列表"),
                    trailing: GlyphIcon(Glyphs.chevronForward, size: 16),
                  ),
                ),
                AppStyle.divider,
                PressSurface(
                  fill: AppPalette.transparent,
                  shape: AppShape.none,
                  onPressed: controller.syncHistory,
                  child: const ListRow(
                    leading: Icon(AppIcons.history),
                    title: Text("发送观看记录"),
                    trailing: GlyphIcon(Glyphs.chevronForward, size: 16),
                  ),
                ),
                AppStyle.divider,
                PressSurface(
                  fill: AppPalette.transparent,
                  shape: AppShape.none,
                  onPressed: controller.syncBlockedWord,
                  child: const ListRow(
                    leading: Icon(Remix.shield_keyhole_line),
                    title: Text("发送弹幕屏蔽词"),
                    trailing: GlyphIcon(Glyphs.chevronForward, size: 16),
                  ),
                ),
              ],
            ),
          ),
          const SettingsSectionHeader("已连接设备"),
          SettingsCard(
            child: Obx(
              () => ListView.separated(
                padding: EdgeInsets.zero,
                itemCount: controller.roomUsers.length,
                shrinkWrap: true,
                separatorBuilder: (context, index) => AppStyle.divider,
                physics: const NeverScrollableScrollPhysics(),
                itemBuilder: (BuildContext context, int index) {
                  var user = controller.roomUsers[index];
                  return ListRow(
                    leading: SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(
                        child: buildIcon(user.platform),
                      ),
                    ),
                    title: Text.rich(
                      TextSpan(
                        text: user.shortId,
                        style: const TextStyle(fontSize: 16),
                        children: user.isCreator!
                            ? [
                                WidgetSpan(
                                  alignment: PlaceholderAlignment.middle,
                                  child: Container(
                                    margin: AppStyle.edgeInsetsL8,
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: scheme.primaryContainer,
                                      borderRadius: BorderRadius.circular(AppCorner.full),
                                    ),
                                    child: Text(
                                      "创建者",
                                      style: TextStyle(
                                        color: scheme.onPrimaryContainer,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ),
                              ]
                            : null,
                      ),
                    ),
                    subtitle: Text("${user.app} - v${user.version}"),
                    trailing:
                        controller.signalR.hubConnection?.connectionId == user.connectionId ? const Text("本机") : null,
                  );
                },
              ),
            ),
          )
        ],
      ),
    );
  }

  Widget buildIcon(String platform) {
    if (platform == "android") {
      return const Icon(Remix.android_line);
    } else if (platform == "ios") {
      return const Icon(Remix.apple_line);
    } else if (platform == "tv") {
      return const Icon(Remix.tv_2_line);
    } else if (platform == "windows") {
      return const Icon(Remix.microsoft_fill);
    } else if (platform == "xbox") {
      return const Icon(Remix.xbox_line);
    } else if (platform == "macos") {
      return const Icon(Remix.mac_line);
    } else if (platform == "linux") {
      return const Icon(Remix.ubuntu_line);
    } else {
      return const Icon(Remix.device_line);
    }
  }
}
