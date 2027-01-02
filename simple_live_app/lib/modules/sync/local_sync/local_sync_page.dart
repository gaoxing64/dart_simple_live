import 'dart:io';

import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/modules/sync/local_sync/local_sync_controller.dart';
import 'package:simple_live_app/services/sync_service.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/settings/m3e_segmented_group.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';

class LocalSyncPage extends GetView<LocalSyncController> {
  const LocalSyncPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return PrismPageScaffold(
      title: '局域网数据同步',
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: TextButton(
            onPressed: controller.showInfo,
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(AppIcons.qrCodeRounded, size: 18),
                SizedBox(width: 4),
                Text("信息"),
              ],
            ),
          ),
        ),
      ],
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
                  Text('客户端地址', style: AppTextStyle.caption1.of(context)),
                  AppStyle.vGap4,
                  TextField(
                    controller: controller.addressController,
                    autocorrect: false,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => controller.connect(),
                    decoration: InputDecoration(
                      hintText: '请输入地址或扫码自动填写',
                      suffixIcon: (Platform.isAndroid || Platform.isIOS)
                          ? TextButton(
                              onPressed: controller.toScanQr,
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Remix.qr_scan_line, size: 16),
                                  SizedBox(width: 4),
                                  Text("扫一扫"),
                                ],
                              ),
                            )
                          : null,
                    ),
                  ),
                  AppStyle.vGap12,
                  FilledButton(
                    onPressed: controller.connect,
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(AppIcons.linkRounded, size: 18),
                        SizedBox(width: 6),
                        Text("连接"),
                      ],
                    ),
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
                      style: AppTextStyle.footnote.of(context, emphasized: true).copyWith(
                            color: scheme.primary,
                            fontFeatures: kTabularFigures,
                          ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: "刷新设备列表",
                  onPressed: () {
                    AppHaptics.selection();
                    SyncService.instance.refreshClients();
                  },
                  icon: const Icon(AppIcons.refresh, size: 20),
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
                        AppIcons.devicesOutlined,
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
                  PressSurface(
                    fill: AppPalette.transparent,
                    shape: AppShape.none,
                    onPressed: () => controller.connectClient(client),
                    child: ListRow(
                      leading: Icon(
                        AppIcons.devicesRounded,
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
                      trailing: GlyphIcon(
                        Glyphs.chevronForward,
                        size: 16,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            );
          }),
        ],
      ),
    );
  }
}
