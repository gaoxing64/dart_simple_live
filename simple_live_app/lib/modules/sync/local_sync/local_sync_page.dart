import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/modules/sync/local_sync/local_sync_controller.dart';
import 'package:simple_live_app/services/sync_service.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/settings/m3e_segmented_group.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';

class LocalSyncPage extends GetView<LocalSyncController> {
  const LocalSyncPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('局域网数据同步'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton.icon(
              onPressed: controller.showInfo,
              icon: const Icon(Icons.qr_code_rounded, size: 18),
              label: const Text("信息"),
            ),
          ),
        ],
      ),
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
                  TextField(
                    controller: controller.addressController,
                    autocorrect: false,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => controller.connect(),
                    decoration: InputDecoration(
                      labelText: '客户端地址',
                      hintText: '请输入地址或扫码自动填写',
                      suffixIcon: Visibility(
                        visible: Platform.isAndroid || Platform.isIOS,
                        child: TextButton.icon(
                          onPressed: controller.toScanQr,
                          icon: const Icon(Remix.qr_scan_line, size: 18),
                          label: const Text("扫一扫"),
                        ),
                      ),
                    ),
                  ),
                  AppStyle.vGap12,
                  FilledButton.icon(
                    onPressed: controller.connect,
                    icon: const Icon(Icons.link_rounded, size: 18),
                    label: const Text("连接"),
                  ),
                ],
              ),
            ),
          ),
          AppStyle.vGap8,
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
            child: Row(
              children: [
                Expanded(
                  child: Obx(
                    () => Text(
                      "已发现设备 (${SyncService.instance.scanClients.length.humanizedCount(locale: 'zh_CN')})",
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w600,
                            fontFeatures: kTabularFigures,
                          ),
                    ),
                  ),
                ),
                IconButton(
                  style: AppStyle.iconButtonStyle(scheme),
                  tooltip: "刷新设备列表",
                  onPressed: () {
                    M3EHaptics.selection();
                    SyncService.instance.refreshClients();
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                ),
              ],
            ),
          ),
          Obx(() {
            final clients = SyncService.instance.scanClients;
            if (clients.isEmpty) {
              return SettingsCard(
                child: Padding(
                  padding: AppStyle.edgeInsetsA24,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.devices_outlined,
                        size: 32,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                      ),
                      AppStyle.vGap8,
                      Text(
                        "暂未发现局域网设备",
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: scheme.onSurface,
                        ),
                      ),
                      AppStyle.vGap4,
                      Text(
                        "如果无法扫描到设备，请在上方手动输入地址",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
            return M3ESegmentedGroup(
              children: [
                for (final client in clients)
                  ListTile(
                    leading: Icon(
                      Icons.devices_rounded,
                      color: scheme.primary,
                    ),
                    title: Text(client.name),
                    subtitle: Text(
                      client.address,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontFeatures: kTabularFigures,
                      ),
                    ),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: scheme.onSurfaceVariant,
                    ),
                    onTap: () => controller.connectClient(client),
                  ),
              ],
            );
          }),
        ],
      ),
    );
  }
}
