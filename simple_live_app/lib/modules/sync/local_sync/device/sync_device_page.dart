import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/modules/sync/local_sync/device/sync_device_controller.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/settings/m3e_segmented_group.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';

class SyncDevicePage extends GetView<SyncDeviceController> {
  const SyncDevicePage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text("同步设备"),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          BottomPadding.of(context, minimum: 20),
        ),
        children: [
          SettingsCard(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: M3EShape.radiusMedium,
                ),
                child: IconTheme(
                  data: IconThemeData(color: scheme.onSecondaryContainer, size: 22),
                  child: buildIcon(),
                ),
              ),
              title: Text(
                controller.info.name,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                "${controller.info.type.toUpperCase()} · ${controller.info.address}",
                style: TextStyle(color: scheme.onSurfaceVariant, fontFeatures: kTabularFigures),
              ),
            ),
          ),
          const SettingsSectionHeader("同步数据"),
          M3ESegmentedGroup(
            children: [
              ListTile(
                leading: const Icon(Remix.heart_line),
                title: const Text("同步关注列表"),
                trailing: Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
                onTap: controller.syncFollowAndTag,
              ),
              ListTile(
                leading: const Icon(Icons.history_rounded),
                title: const Text("同步观看记录"),
                trailing: Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
                onTap: controller.syncHistory,
              ),
              ListTile(
                leading: const Icon(Remix.shield_keyhole_line),
                title: const Text("同步弹幕屏蔽词"),
                trailing: Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
                onTap: controller.syncBlockedWord,
              ),
              ListTile(
                leading: const Icon(Remix.account_circle_line),
                title: const Text("同步哔哩哔哩账号"),
                trailing: Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
                onTap: () => controller.syncAccount(siteId: Constant.kBiliBili),
              ),
              ListTile(
                leading: const Icon(Remix.account_circle_line),
                title: const Text("同步斗鱼账号"),
                trailing: Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
                onTap: () => controller.syncAccount(siteId: Constant.kDouyu),
              ),
              ListTile(
                leading: const Icon(Remix.tiktok_line),
                title: const Text("同步抖音账号"),
                trailing: Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
                onTap: () => controller.syncAccount(siteId: Constant.kDouyin),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget buildIcon() {
    final icon = controller.info.type.toLowerCase();
    return switch (icon) {
      "android" => const Icon(Remix.android_line),
      "ios" => const Icon(Remix.apple_line),
      "tv" => const Icon(Remix.tv_2_line),
      "windows" => const Icon(Remix.microsoft_fill),
      "macos" => const Icon(Remix.mac_line),
      "linux" => const Icon(Remix.ubuntu_line),
      _ => const Icon(Remix.device_line),
    };
  }
}
