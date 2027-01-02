import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/routes/route_path.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';

class SyncPage extends StatelessWidget {
  const SyncPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return PrismPageScaffold(
      title: "数据同步",
      actions: [
        if (GetPlatform.isAndroid || GetPlatform.isIOS)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(
              onPressed: () async {
                final result = await AppRouter.pushNamed<String>(RoutePath.kSyncScan);
                if (result == null || result.isEmpty) {
                  return;
                }
                if (result.length == 5) {
                  AppRouter.pushNamed(RoutePath.kRemoteSyncRoom, arguments: result);
                } else {
                  AppRouter.pushNamed(RoutePath.kLocalSync, arguments: result);
                }
              },
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Remix.qr_scan_line, size: 18),
                  SizedBox(width: 6),
                  Text("扫一扫"),
                ],
              ),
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
          const SettingsSectionHeader("远程同步", topPadding: 8),
          SettingsCard(
            child: PressSurface(
              fill: AppPalette.transparent,
              shape: AppShape.none,
              onPressed: () {
                AppRouter.pushNamed(RoutePath.kRemoteSyncWebDav);
              },
              child: ListRow(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(AppCorner.sm),
                  ),
                  child: Icon(AppIcons.cloudUploadOutlined, color: scheme.onSecondaryContainer),
                ),
                title: const Text("WebDAV"),
                subtitle: Text(
                  "通过 WebDAV 在多设备间同步数据",
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                trailing: GlyphIcon(Glyphs.chevronForward, size: 16, color: scheme.onSurfaceVariant),
              ),
            ),
          ),
          const SettingsSectionHeader("局域网同步", topPadding: 20),
          SettingsCard(
            child: PressSurface(
              fill: AppPalette.transparent,
              shape: AppShape.none,
              onPressed: () {
                AppRouter.pushNamed(RoutePath.kLocalSync);
              },
              child: ListRow(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(AppCorner.sm),
                  ),
                  child: Icon(Remix.device_line, color: scheme.onTertiaryContainer),
                ),
                title: const Text("局域网同步"),
                subtitle: Text(
                  "在同一局域网内直连同步数据",
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                trailing: GlyphIcon(Glyphs.chevronForward, size: 16, color: scheme.onSurfaceVariant),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
