import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/modules/sync/remote_sync/room/remote_sync_room_controller.dart';
import 'package:simple_live_app/services/signalr_service.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/m3e_loading_indicator.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';

class RemoteSyncRoomPage extends GetView<RemoteSyncRoomController> {
  const RemoteSyncRoomPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("数据同步"),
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
                              color: Colors.green,
                              shape: BoxShape.circle,
                            ),
                          ),
                          AppStyle.hGap8,
                          const Text(
                            '已连接',
                            style: TextStyle(
                              fontSize: 14,
                            ),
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
                              color: Colors.red,
                              shape: BoxShape.circle,
                            ),
                          ),
                          AppStyle.hGap8,
                          const Text(
                            '断开连接',
                            style: TextStyle(
                              fontSize: 14,
                            ),
                          ),
                        ],
                      );
                    default:
                      return const Row(
                        children: [
                          M3ELoadingIndicator(size: 18),
                          AppStyle.hGap4,
                          Text(
                            '连接中',
                            style: TextStyle(
                              fontSize: 14,
                            ),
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
      ),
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
              color: Theme.of(context).colorScheme.tertiaryContainer.withValues(alpha: 0.55),
              borderRadius: M3EShape.radiusLarge,
            ),
            child: Text(
              "提示：远程房间同步经由第三方中转服务器传输，未启用端到端加密，仅建议同步关注、历史与屏蔽词等非账号数据。",
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onTertiaryContainer,
                height: 1.4,
              ),
            ),
          ),
          Visibility(
            visible: controller.roomId.isEmpty,
            child: SettingsCard(
              child: ListTile(
                visualDensity: VisualDensity.compact,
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
              () => ListTile(
                contentPadding: AppStyle.edgeInsetsL12,
                title: SelectableText(
                  controller.currentRoomId.value,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                trailing: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: "复制房间号",
                      icon: const Icon(
                        Icons.copy,
                        size: 20,
                      ),
                      onPressed: () {
                        Utils.copyToClipboard(controller.currentRoomId.value);
                      },
                    ),
                    IconButton(
                      tooltip: "显示二维码",
                      icon: const Icon(
                        Icons.qr_code,
                        size: 20,
                      ),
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
                ListTile(
                  leading: const Icon(Remix.heart_line),
                  title: const Text("发送关注列表"),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    controller.syncFollow();
                  },
                ),
                AppStyle.divider,
                ListTile(
                  leading: const Icon(Icons.history),
                  title: const Text("发送观看记录"),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    controller.syncHistory();
                  },
                ),
                AppStyle.divider,
                ListTile(
                  leading: const Icon(Remix.shield_keyhole_line),
                  title: const Text("发送弹幕屏蔽词"),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    controller.syncBlockedWord();
                  },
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
                  return ListTile(
                    visualDensity: VisualDensity.compact,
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
                                      color: Theme.of(context).colorScheme.primaryContainer,
                                      borderRadius: M3EShape.radiusFull,
                                    ),
                                    child: Text(
                                      "创建者",
                                      style: TextStyle(
                                        color: Theme.of(context).colorScheme.onPrimaryContainer,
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
                    trailing: Visibility(
                      visible: controller.signalR.hubConnection?.connectionId == user.connectionId,
                      child: const Text(
                        "本机",
                      ),
                    ),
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
