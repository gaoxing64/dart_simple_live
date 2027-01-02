import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/modules/sync/local_sync/device/sync_device_controller.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/settings/m3e_segmented_group.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';

class SyncDevicePage extends GetView<SyncDeviceController> {
  const SyncDevicePage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return PrismPageScaffold(
      title: "同步设备",
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          BottomPadding.of(context, minimum: 20),
        ),
        children: [
          SettingsCard(
            child: ListRow(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              leading: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(AppCorner.sm),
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
              PressSurface(
                fill: AppPalette.transparent,
                shape: AppShape.none,
                onPressed: controller.syncFollowAndTag,
                child: ListRow(
                  leading: const Icon(Remix.heart_line),
                  title: const Text("同步关注列表"),
                  trailing: GlyphIcon(Glyphs.chevronForward, size: 16, color: scheme.onSurfaceVariant),
                ),
              ),
              PressSurface(
                fill: AppPalette.transparent,
                shape: AppShape.none,
                onPressed: controller.syncHistory,
                child: ListRow(
                  leading: const Icon(AppIcons.historyRounded),
                  title: const Text("同步观看记录"),
                  trailing: GlyphIcon(Glyphs.chevronForward, size: 16, color: scheme.onSurfaceVariant),
                ),
              ),
              PressSurface(
                fill: AppPalette.transparent,
                shape: AppShape.none,
                onPressed: controller.syncBlockedWord,
                child: ListRow(
                  leading: const Icon(Remix.shield_keyhole_line),
                  title: const Text("同步弹幕屏蔽词"),
                  trailing: GlyphIcon(Glyphs.chevronForward, size: 16, color: scheme.onSurfaceVariant),
                ),
              ),
              PressSurface(
                fill: AppPalette.transparent,
                shape: AppShape.none,
                onPressed: () => controller.syncAccount(siteId: Constant.kBiliBili),
                child: ListRow(
                  leading: const Icon(Remix.account_circle_line),
                  title: const Text("同步哔哩哔哩账号"),
                  trailing: GlyphIcon(Glyphs.chevronForward, size: 16, color: scheme.onSurfaceVariant),
                ),
              ),
              PressSurface(
                fill: AppPalette.transparent,
                shape: AppShape.none,
                onPressed: () => controller.syncAccount(siteId: Constant.kDouyu),
                child: ListRow(
                  leading: const Icon(Remix.account_circle_line),
                  title: const Text("同步斗鱼账号"),
                  trailing: GlyphIcon(Glyphs.chevronForward, size: 16, color: scheme.onSurfaceVariant),
                ),
              ),
              PressSurface(
                fill: AppPalette.transparent,
                shape: AppShape.none,
                onPressed: () => controller.syncAccount(siteId: Constant.kDouyin),
                child: ListRow(
                  leading: const Icon(Remix.tiktok_line),
                  title: const Text("同步抖音账号"),
                  trailing: GlyphIcon(Glyphs.chevronForward, size: 16, color: scheme.onSurfaceVariant),
                ),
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
