import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/routes/route_path.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';

class SyncPage extends StatelessWidget {
  const SyncPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text("数据同步"),
        actions: [
          Visibility(
            visible: GetPlatform.isAndroid || GetPlatform.isIOS,
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton.tonalIcon(
                onPressed: () async {
                  var result = await Get.toNamed(RoutePath.kSyncScan);
                  if (result == null || result.isEmpty) {
                    return;
                  }
                  if (result.length == 5) {
                    Get.toNamed(RoutePath.kRemoteSyncRoom, arguments: result);
                  } else {
                    Get.toNamed(RoutePath.kLocalSync, arguments: result);
                  }
                },
                icon: const Icon(Remix.qr_scan_line, size: 18),
                label: const Text("扫一扫"),
              ),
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
          const SettingsSectionHeader("远程同步", topPadding: 8),
          SettingsCard(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: M3EShape.radiusMedium,
                ),
                child: Icon(Icons.cloud_upload_outlined, color: scheme.onSecondaryContainer),
              ),
              title: const Text("WebDAV"),
              subtitle: Text(
                "通过 WebDAV 在多设备间同步数据",
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              trailing: Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
              onTap: () {
                Get.toNamed(RoutePath.kRemoteSyncWebDav);
              },
            ),
          ),
          const SettingsSectionHeader("局域网同步", topPadding: 20),
          SettingsCard(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: scheme.tertiaryContainer,
                  borderRadius: M3EShape.radiusMedium,
                ),
                child: Icon(Remix.device_line, color: scheme.onTertiaryContainer),
              ),
              title: const Text("局域网同步"),
              subtitle: Text(
                "在同一局域网内直连同步数据",
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              trailing: Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
              onTap: () {
                Get.toNamed(RoutePath.kLocalSync);
              },
            ),
          ),
        ],
      ),
    );
  }
}
