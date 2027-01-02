import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/remote_sync_webdav_controller.dart';
import 'package:simple_live_app/routes/route_path.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/settings/m3e_segmented_group.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';
import 'package:simple_live_app/widgets/ui/secondary_tap_region.dart';

class RemoteSyncWebDAVPage extends GetView<RemoteSyncWebDAVController> {
  const RemoteSyncWebDAVPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return PrismPageScaffold(
      title: "WebDAV 同步",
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
                      PressSurface(
                        fill: AppPalette.transparent,
                        shape: AppShape.none,
                        onPressed: () {
                          AppRouter.pushNamed(RoutePath.kRemoteSyncWebDavConfig);
                        },
                        child: ListRow(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          title: const Text("点击登录"),
                          leading: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer,
                              borderRadius: BorderRadius.circular(AppCorner.sm),
                            ),
                            child: Icon(AppIcons.loginRounded, color: scheme.onPrimaryContainer),
                          ),
                          subtitle: Text(
                            "登录后可以同步您的所有数据",
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                          trailing: GlyphIcon(Glyphs.chevronForward, size: 16, color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SettingsSectionHeader("账号与目录", topPadding: 4),
                      M3ESegmentedGroup(
                        children: [
                          PressSurface(
                            fill: AppPalette.transparent,
                            shape: AppShape.none,
                            onPressed: controller.onLogout,
                            child: ListRow(
                              title: const Text("已登录"),
                              leading: const Icon(AppIcons.cloudDoneOutlined),
                              subtitle: Text(
                                controller.user.value,
                                style: TextStyle(color: scheme.onSurfaceVariant),
                              ),
                              trailing: Icon(AppIcons.logoutRounded, color: scheme.onSurfaceVariant),
                            ),
                          ),
                          Obx(
                            () => PressSurface(
                              fill: AppPalette.transparent,
                              shape: AppShape.none,
                              onPressed: _showEditBackupDirectory,
                              child: ListRow(
                                title: const Text("云端备份目录"),
                                leading: const Icon(AppIcons.driveFolderUploadOutlined),
                                subtitle: Text(
                                  controller.webDavBackupDirectory.value,
                                  style: TextStyle(color: scheme.onSurfaceVariant),
                                ),
                                trailing: GlyphIcon(Glyphs.chevronForward, size: 16, color: scheme.onSurfaceVariant),
                              ),
                            ),
                          ),
                          Obx(
                            () => PressSurface(
                              fill: AppPalette.transparent,
                              shape: AppShape.none,
                              onPressed: () => controller.configureBackupPassphrase(),
                              child: ListRow(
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
                                        icon: Icon(AppIcons.deleteOutlineRounded, color: scheme.onSurfaceVariant),
                                        onPressed: controller.clearBackupPassphrase,
                                      )
                                    : GlyphIcon(Glyphs.chevronForward, size: 16, color: scheme.onSurfaceVariant),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SettingsSectionHeader("同步操作"),
                      M3ESegmentedGroup(
                        children: [
                          PressSurface(
                            fill: AppPalette.transparent,
                            shape: AppShape.none,
                            onPressed: controller.doWebDAVUpload,
                            child: ListRow(
                              title: const Text("上传到云端"),
                              subtitle: Text(
                                "上次上传：${controller.lastUploadTime}",
                                style: TextStyle(color: scheme.onSurfaceVariant, fontFeatures: kTabularFigures),
                              ),
                              leading: const Icon(AppIcons.cloudUploadOutlined),
                              trailing: GlyphIcon(Glyphs.chevronForward, size: 16, color: scheme.onSurfaceVariant),
                            ),
                          ),
                          SecondaryTapRegion(
                            onSecondaryTap: showSetting,
                            child: GestureDetector(
                              onLongPress: showSetting,
                              child: PressSurface(
                                fill: AppPalette.transparent,
                                shape: AppShape.none,
                                onPressed: controller.doWebDAVRecovery,
                                child: ListRow(
                                  title: const Text("恢复到本地"),
                                  subtitle: Text(
                                    "上次恢复：${controller.lastRecoverTime}",
                                    style: TextStyle(color: scheme.onSurfaceVariant, fontFeatures: kTabularFigures),
                                  ),
                                  leading: const Icon(AppIcons.cloudDownloadOutlined),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: "WebDAV 设置",
                                        icon: const Icon(AppIcons.settingsOutlined),
                                        onPressed: showSetting,
                                      ),
                                      GlyphIcon(Glyphs.chevronForward, size: 16, color: scheme.onSurfaceVariant),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          SecondaryTapRegion(
                            onSecondaryTap: showSetting,
                            child: GestureDetector(
                              onLongPress: showSetting,
                              child: PressSurface(
                                fill: AppPalette.transparent,
                                shape: AppShape.none,
                                onPressed: controller.doWebDAVBidirectional,
                                child: ListRow(
                                  title: const Text("双向同步数据"),
                                  subtitle: Text(
                                    "上次同步：${controller.lastRecoverTime}",
                                    style: TextStyle(color: scheme.onSurfaceVariant, fontFeatures: kTabularFigures),
                                  ),
                                  leading: const Icon(AppIcons.cloudSyncOutlined),
                                  trailing: GlyphIcon(Glyphs.chevronForward, size: 16, color: scheme.onSurfaceVariant),
                                ),
                              ),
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

  Widget _checkRow({
    required IconData icon,
    required String title,
    String? subtitle,
    required bool value,
    required VoidCallback onToggle,
  }) {
    return PressSurface(
      fill: AppPalette.transparent,
      shape: AppShape.none,
      onPressed: () {
        AppHaptics.selection();
        onToggle();
      },
      child: ListRow(
        leading: Icon(icon),
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle),
        trailing: Checkbox(
          value: value,
          onChanged: (_) {
            AppHaptics.selection();
            onToggle();
          },
        ),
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
                () => _checkRow(
                  icon: Remix.heart_line,
                  title: "同步关注列表",
                  value: controller.isSyncFollows.value,
                  onToggle: controller.changeIsSyncFollows,
                ),
              ),
              Obx(
                () => _checkRow(
                  icon: AppIcons.historyRounded,
                  title: "同步播放历史记录",
                  value: controller.isSyncHistories.value,
                  onToggle: controller.changeIsSyncHistories,
                ),
              ),
              Obx(
                () => _checkRow(
                  icon: Remix.shield_keyhole_line,
                  title: "同步屏蔽字",
                  value: controller.isSyncBlockWord.value,
                  onToggle: controller.changeIsSyncBlockWord,
                ),
              ),
              Obx(
                () => _checkRow(
                  icon: Remix.account_circle_line,
                  title: "同步用户平台账号",
                  subtitle: "需先设置加密口令，避免云端明文存储 Cookie",
                  value: controller.isSyncAccount.value,
                  onToggle: controller.changeIsSyncAccount,
                ),
              ),
              Obx(
                () => _checkRow(
                  icon: Remix.user_settings_line,
                  title: "同步用户设置",
                  value: controller.isSyncSetting.value,
                  onToggle: controller.changeIsSyncSetting,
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
