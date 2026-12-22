import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/remote_sync_webdav_controller.dart';
import 'package:simple_live_app/routes/route_path.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/settings/m3e_segmented_group.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';
import 'package:simple_live_app/widgets/ui/secondary_tap_region.dart';

class RemoteSyncWebDAVPage extends GetView<RemoteSyncWebDAVController> {
  const RemoteSyncWebDAVPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text("WebDAV 同步"),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          BottomPadding.of(context, minimum: 20),
        ),
        children: [
          Obx(
            () => controller.notLogin.value
                ? M3ESegmentedGroup(
                    children: [
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        title: const Text("点击登录"),
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: M3EShape.radiusMedium,
                          ),
                          child: Icon(Icons.login_rounded, color: scheme.onPrimaryContainer),
                        ),
                        subtitle: Text(
                          "登录后可以同步您的所有数据",
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                        trailing: Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
                        onTap: () {
                          Get.toNamed(RoutePath.kRemoteSyncWebDavConfig);
                        },
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SettingsSectionHeader("账号与目录", topPadding: 4),
                      M3ESegmentedGroup(
                        children: [
                          ListTile(
                            title: const Text("已登录"),
                            leading: const Icon(Icons.cloud_done_outlined),
                            subtitle: Text(
                              controller.user.value,
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                            trailing: Icon(Icons.logout_rounded, color: scheme.onSurfaceVariant),
                            onTap: controller.onLogout,
                          ),
                          Obx(
                            () => ListTile(
                              title: const Text("云端备份目录"),
                              leading: const Icon(Icons.drive_folder_upload_outlined),
                              subtitle: Text(
                                controller.webDavBackupDirectory.value,
                                style: TextStyle(color: scheme.onSurfaceVariant),
                              ),
                              trailing: Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
                              onTap: _showEditBackupDirectory,
                            ),
                          ),
                          Obx(
                            () => ListTile(
                              title: const Text("备份加密口令"),
                              leading: const Icon(Remix.lock_password_line),
                              subtitle: Text(
                                controller.hasBackupPassphrase.value
                                    ? "已设置（同步将使用 AES-256-GCM 加密）"
                                    : "未设置（开启同步平台账号时需设置）",
                                style: TextStyle(color: scheme.onSurfaceVariant),
                              ),
                              trailing: controller.hasBackupPassphrase.value
                                  ? IconButton(
                                      tooltip: "清除本机口令",
                                      icon: Icon(Icons.delete_outline_rounded, color: scheme.onSurfaceVariant),
                                      onPressed: controller.clearBackupPassphrase,
                                    )
                                  : Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
                              onTap: () => controller.configureBackupPassphrase(),
                            ),
                          ),
                        ],
                      ),
                      const SettingsSectionHeader("同步操作"),
                      M3ESegmentedGroup(
                        children: [
                          ListTile(
                            title: const Text("上传到云端"),
                            subtitle: Text(
                              "上次上传：${controller.lastUploadTime}",
                              style: TextStyle(color: scheme.onSurfaceVariant, fontFeatures: kTabularFigures),
                            ),
                            leading: const Icon(Icons.cloud_upload_outlined),
                            trailing: Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
                            onTap: controller.doWebDAVUpload,
                          ),
                          SecondaryTapRegion(
                            onSecondaryTap: showSetting,
                            child: ListTile(
                              title: const Text("恢复到本地"),
                              subtitle: Text(
                                "上次恢复：${controller.lastRecoverTime}",
                                style: TextStyle(color: scheme.onSurfaceVariant, fontFeatures: kTabularFigures),
                              ),
                              leading: const Icon(Icons.cloud_download_outlined),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    style: AppStyle.iconButtonStyle(scheme),
                                    tooltip: "WebDAV 设置",
                                    icon: const Icon(Icons.settings_outlined),
                                    onPressed: showSetting,
                                  ),
                                  Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
                                ],
                              ),
                              onTap: controller.doWebDAVRecovery,
                              onLongPress: showSetting,
                            ),
                          ),
                          SecondaryTapRegion(
                            onSecondaryTap: showSetting,
                            child: ListTile(
                              title: const Text("双向同步数据"),
                              subtitle: Text(
                                "上次同步：${controller.lastRecoverTime}",
                                style: TextStyle(color: scheme.onSurfaceVariant, fontFeatures: kTabularFigures),
                              ),
                              leading: const Icon(Icons.cloud_sync_outlined),
                              trailing: Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
                              onTap: controller.doWebDAVBidirectional,
                              onLongPress: showSetting,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  void showSetting() {
    Utils.showBottomSheet(
      title: '同步选项',
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        children: [
          M3ESegmentedGroup(
            children: [
              Obx(
                () => CheckboxListTile(
                  secondary: const Icon(Remix.heart_line),
                  title: const Text("同步关注列表"),
                  value: controller.isSyncFollows.value,
                  controlAffinity: ListTileControlAffinity.trailing,
                  onChanged: (value) {
                    M3EHaptics.selection();
                    controller.changeIsSyncFollows();
                  },
                ),
              ),
              Obx(
                () => CheckboxListTile(
                  secondary: const Icon(Icons.history_rounded),
                  title: const Text("同步播放历史记录"),
                  value: controller.isSyncHistories.value,
                  controlAffinity: ListTileControlAffinity.trailing,
                  onChanged: (value) {
                    M3EHaptics.selection();
                    controller.changeIsSyncHistories();
                  },
                ),
              ),
              Obx(
                () => CheckboxListTile(
                  secondary: const Icon(Remix.shield_keyhole_line),
                  title: const Text("同步屏蔽字"),
                  value: controller.isSyncBlockWord.value,
                  controlAffinity: ListTileControlAffinity.trailing,
                  onChanged: (value) {
                    M3EHaptics.selection();
                    controller.changeIsSyncBlockWord();
                  },
                ),
              ),
              Obx(
                () => CheckboxListTile(
                  secondary: const Icon(Remix.account_circle_line),
                  title: const Text("同步用户平台账号"),
                  subtitle: const Text("需先设置加密口令，避免云端明文存储 Cookie"),
                  value: controller.isSyncAccount.value,
                  controlAffinity: ListTileControlAffinity.trailing,
                  onChanged: (value) {
                    M3EHaptics.selection();
                    controller.changeIsSyncAccount();
                  },
                ),
              ),
              Obx(
                () => CheckboxListTile(
                  secondary: const Icon(Remix.user_settings_line),
                  title: const Text("同步用户设置"),
                  value: controller.isSyncSetting.value,
                  controlAffinity: ListTileControlAffinity.trailing,
                  onChanged: (value) {
                    M3EHaptics.selection();
                    controller.changeIsSyncSetting();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showEditBackupDirectory() async {
    var directory = await Utils.showEditTextDialog(
      controller.webDavBackupDirectory.value,
      title: "修改远程备份文件夹",
    );
    if (directory == null || directory.isEmpty) {
      return;
    }
    controller.setWebDavBackupDirectory(newDirectory: directory);
  }
}
