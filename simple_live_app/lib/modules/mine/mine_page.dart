import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/routes/route_path.dart';
import 'package:simple_live_app/services/proxy/proxy_service.dart';
import 'package:simple_live_app/services/signalr_service.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/settings/m3e_segmented_group.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';
import 'package:simple_live_app/widgets/top_progressive_fade.dart';
import 'package:url_launcher/url_launcher_string.dart';

class MinePage extends StatelessWidget {
  const MinePage({super.key});

  String get _versionLabel {
    final ver = Utils.packageInfo.version;
    final build = Utils.packageInfo.buildNumber;
    return build.isNotEmpty ? 'v$ver ($build)' : 'v$ver';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final topPadding = MediaQuery.paddingOf(context).top + 12;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        systemNavigationBarColor: Colors.transparent,
      ),
      child: TopProgressiveFade(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            topPadding,
            16,
            BottomPadding.of(context, minimum: 16),
          ),
          children: [
            _HeroBrandCard(
              versionLabel: _versionLabel,
              onTap: () => _showAboutSheet(context),
            ),
            AppStyle.vGap16,
            _QuickActionGrid(
              items: [
                _QuickActionItem(
                  icon: Remix.history_line,
                  label: "观看记录",
                  onTap: () => Get.toNamed(RoutePath.kHistory),
                ),
                _QuickActionItem(
                  icon: Remix.account_circle_line,
                  label: "平台配置",
                  onTap: () => Get.toNamed(RoutePath.kSettingsAccount),
                ),
                _QuickActionItem(
                  icon: Icons.devices_rounded,
                  label: "数据同步",
                  onTap: () => Get.toNamed(RoutePath.kSync),
                ),
                _QuickActionItem(
                  icon: Remix.link,
                  label: "链接解析",
                  onTap: () => Get.toNamed(RoutePath.kTools),
                ),
              ],
            ),
            const SettingsSectionHeader("偏好设置", topPadding: 20),
            M3ESegmentedGroup(
              children: [
                _MineNavTile(
                  icon: Remix.moon_line,
                  title: "外观设置",
                  onTap: () => Get.toNamed(RoutePath.kAppstyleSetting),
                ),
                _MineNavTile(
                  icon: Remix.home_2_line,
                  title: "主页设置",
                  onTap: () => Get.toNamed(RoutePath.kSettingsIndexed),
                ),
                _MineNavTile(
                  icon: Remix.play_circle_line,
                  title: "直播设置",
                  onTap: () => Get.toNamed(RoutePath.kSettingsPlay),
                ),
                _MineNavTile(
                  icon: Remix.text,
                  title: "弹幕设置",
                  onTap: () => Get.toNamed(RoutePath.kSettingsDanmu),
                ),
                _MineNavTile(
                  icon: Remix.timer_2_line,
                  title: "定时关闭",
                  onTap: () => Get.toNamed(RoutePath.kSettingsAutoExit),
                ),
                Builder(builder: (context) {
                  final proxyService = ProxyService.maybeInstance;
                  if (proxyService == null) {
                    return _MineNavTile(
                      icon: Remix.global_line,
                      title: "网络代理",
                      onTap: () => Get.toNamed(RoutePath.kSettingsProxy),
                    );
                  }
                  return Obx(
                    () => _MineNavTile(
                      icon: Remix.global_line,
                      title: "网络代理",
                      trailingText: proxyService.effectiveStatus.value.shortSummary,
                      onTap: () => Get.toNamed(RoutePath.kSettingsProxy),
                    ),
                  );
                }),
                _MineNavTile(
                  icon: Remix.apps_line,
                  title: "其他设置",
                  onTap: () => Get.toNamed(RoutePath.kSettingsOther),
                ),
                if (kDebugMode)
                  _MineNavTile(
                    icon: Remix.bug_line,
                    title: "测试",
                    onTap: () async {
                      final signalRService = SignalRService();
                      await signalRService.connect();
                      final room = await signalRService.createRoom();
                      Log.logPrint(room);
                    },
                  ),
              ],
            ),
            const SettingsSectionHeader("关于与支持", topPadding: 20),
            M3ESegmentedGroup(
              children: [
                const _MineNavTile(
                  icon: Remix.error_warning_line,
                  title: "免责声明",
                  onTap: Utils.showStatement,
                ),
                _MineNavTile(
                  icon: Remix.github_line,
                  title: "开源主页",
                  onTap: () {
                    launchUrlString(
                      "https://github.com/gaoxing64/dart_simple_live",
                      mode: LaunchMode.externalApplication,
                    );
                  },
                ),
                _MineNavTile(
                  icon: Remix.upload_2_line,
                  title: "检查更新",
                  trailingText: _versionLabel,
                  onTap: () => Utils.checkUpdate(showMsg: true),
                ),
              ],
            ),
            AppStyle.vGap16,
            Center(
              child: Text(
                "Golive $_versionLabel",
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                  fontFeatures: kTabularFigures,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showAboutSheet(BuildContext context) {
    Get.dialog(
      AboutDialog(
        applicationIcon: ClipRRect(
          borderRadius: M3EShape.radiusLarge,
          child: Image.asset(
            'assets/images/logo.png',
            width: 52,
            height: 52,
          ),
        ),
        applicationName: "Golive",
        applicationVersion: _versionLabel,
        applicationLegalese: "我就默默看你表演",
      ),
    );
  }
}

class _HeroBrandCard extends StatelessWidget {
  const _HeroBrandCard({
    required this.versionLabel,
    required this.onTap,
  });

  final String versionLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.primaryContainer.withValues(alpha: theme.brightness == Brightness.dark ? 0.55 : 0.72),
      borderRadius: M3EShape.radiusExtraLarge,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: M3EShape.radiusExtraLarge,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                width: 60,
                height: 60,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: M3EShape.radiusLargeIncreased,
                ),
                child: Image.asset(
                  'assets/images/logo.png',
                  width: 48,
                  height: 48,
                ),
              ),
              AppStyle.hGap16,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          "Golive",
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: scheme.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: scheme.surface.withValues(alpha: 0.75),
                            borderRadius: M3EShape.radiusFull,
                          ),
                          child: Text(
                            versionLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurface,
                              fontWeight: FontWeight.w600,
                              fontFeatures: kTabularFigures,
                            ),
                          ),
                        ),
                      ],
                    ),
                    AppStyle.vGap4,
                    Text(
                      "我就默默看你表演",
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onPrimaryContainer.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: scheme.onPrimaryContainer.withValues(alpha: 0.75),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActionItem {
  const _QuickActionItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

class _QuickActionGrid extends StatelessWidget {
  const _QuickActionGrid({required this.items});

  final List<_QuickActionItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 560 ? 4 : 2;
        return GridView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            mainAxisExtent: 68,
          ),
          itemBuilder: (context, index) {
            final item = items[index];
            return Material(
              color: isDark ? scheme.surfaceContainer : scheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: M3EShape.radiusLargeIncreased,
                side: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: isDark ? 0.22 : 0.45),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                borderRadius: M3EShape.radiusLargeIncreased,
                onTap: () {
                  M3EHaptics.selection();
                  item.onTap();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: scheme.secondaryContainer,
                          borderRadius: M3EShape.radiusMedium,
                        ),
                        child: Icon(
                          item.icon,
                          size: 20,
                          color: scheme.onSecondaryContainer,
                        ),
                      ),
                      AppStyle.hGap12,
                      Expanded(
                        child: Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// 列表项：显式指定主题色避免从外观设置返回时因 offstage 冻结文字色动画。
class _MineNavTile extends StatelessWidget {
  const _MineNavTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.trailingText,
  });

  final IconData icon;
  final String title;
  final String? trailingText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: M3EShape.radiusMedium,
        ),
        child: Icon(icon, size: 19, color: scheme.onSurfaceVariant),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: scheme.onSurface,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trailingText != null) ...[
            Text(
              trailingText!,
              style: TextStyle(
                fontSize: 12.5,
                color: scheme.onSurfaceVariant,
                fontFeatures: kTabularFigures,
              ),
            ),
            AppStyle.hGap4,
          ],
          Icon(
            Icons.chevron_right_rounded,
            color: scheme.onSurfaceVariant,
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}
