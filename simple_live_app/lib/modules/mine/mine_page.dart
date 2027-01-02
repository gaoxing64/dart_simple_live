import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/prism/app_dialogs.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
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
    final scheme = context.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final topPadding = MediaQuery.paddingOf(context).top + 12;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(systemNavigationBarColor: AppPalette.transparent),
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
                  label: '观看记录',
                  onTap: () => AppRouter.pushNamed(RoutePath.kHistory),
                ),
                _QuickActionItem(
                  icon: Remix.account_circle_line,
                  label: '平台配置',
                  onTap: () => AppRouter.pushNamed(RoutePath.kSettingsAccount),
                ),
                _QuickActionItem(
                  icon: AppIcons.devices,
                  label: '数据同步',
                  onTap: () => AppRouter.pushNamed(RoutePath.kSync),
                ),
                _QuickActionItem(
                  icon: Remix.link,
                  label: '链接解析',
                  onTap: () => AppRouter.pushNamed(RoutePath.kTools),
                ),
              ],
            ),
            const SettingsSectionHeader('偏好设置', topPadding: 20),
            M3ESegmentedGroup(
              children: [
                _MineNavTile(
                  icon: Remix.moon_line,
                  title: '外观设置',
                  onTap: () => AppRouter.pushNamed(RoutePath.kAppstyleSetting),
                ),
                _MineNavTile(
                  icon: Remix.home_2_line,
                  title: '主页设置',
                  onTap: () => AppRouter.pushNamed(RoutePath.kSettingsIndexed),
                ),
                _MineNavTile(
                  icon: Remix.play_circle_line,
                  title: '直播设置',
                  onTap: () => AppRouter.pushNamed(RoutePath.kSettingsPlay),
                ),
                _MineNavTile(
                  icon: Remix.text,
                  title: '弹幕设置',
                  onTap: () => AppRouter.pushNamed(RoutePath.kSettingsDanmu),
                ),
                _MineNavTile(
                  icon: Remix.timer_2_line,
                  title: '定时关闭',
                  onTap: () => AppRouter.pushNamed(RoutePath.kSettingsAutoExit),
                ),
                Builder(builder: (context) {
                  final proxyService = ProxyService.maybeInstance;
                  if (proxyService == null) {
                    return _MineNavTile(
                      icon: Remix.global_line,
                      title: '网络代理',
                      onTap: () => AppRouter.pushNamed(RoutePath.kSettingsProxy),
                    );
                  }
                  return Obx(
                    () => _MineNavTile(
                      icon: Remix.global_line,
                      title: '网络代理',
                      trailingText: proxyService.effectiveStatus.value.shortSummary,
                      onTap: () => AppRouter.pushNamed(RoutePath.kSettingsProxy),
                    ),
                  );
                }),
                _MineNavTile(
                  icon: Remix.apps_line,
                  title: '其他设置',
                  onTap: () => AppRouter.pushNamed(RoutePath.kSettingsOther),
                ),
                if (kDebugMode)
                  _MineNavTile(
                    icon: Remix.bug_line,
                    title: '测试',
                    onTap: () async {
                      final signalRService = SignalRService();
                      await signalRService.connect();
                      final room = await signalRService.createRoom();
                      Log.logPrint(room);
                    },
                  ),
              ],
            ),
            const SettingsSectionHeader('关于与支持', topPadding: 20),
            M3ESegmentedGroup(
              children: [
                const _MineNavTile(
                  icon: Remix.error_warning_line,
                  title: '免责声明',
                  onTap: Utils.showStatement,
                ),
                _MineNavTile(
                  icon: Remix.github_line,
                  title: '开源主页',
                  onTap: () {
                    launchUrlString(
                      'https://github.com/gaoxing64/dart_simple_live',
                      mode: LaunchMode.externalApplication,
                    );
                  },
                ),
                _MineNavTile(
                  icon: Remix.upload_2_line,
                  title: '检查更新',
                  trailingText: _versionLabel,
                  onTap: () => Utils.checkUpdate(showMsg: true),
                ),
              ],
            ),
            AppStyle.vGap16,
            Center(
              child: Text(
                'Golive $_versionLabel',
                style: AppTextStyle.caption2.of(context).copyWith(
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
    AppDialogs.showAbout(
      context: context,
      name: 'Golive',
      version: _versionLabel,
      tagline: '我就默默看你表演',
      icon: ClipRSuperellipse(
        borderRadius: AppRadius.md,
        child: Image.asset(
          'assets/images/logo.png',
          width: 52,
          height: 52,
        ),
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
    final scheme = context.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    return PressSurface(
      fill: scheme.primaryContainer.withValues(alpha: isDark ? 0.55 : 0.72),
      shape: AppShape.xxl,
      onPressed: onTap,
      clipsChild: true,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            DecoratedBox(
              decoration: ShapeDecoration(
                color: SurfaceLevel.card.colorOf(scheme),
                shape: AppShape.lg,
              ),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Image.asset(
                  'assets/images/logo.png',
                  width: 48,
                  height: 48,
                ),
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
                        'Golive',
                        style: AppTextStyle.title2.of(context).copyWith(
                              color: scheme.onPrimaryContainer,
                            ),
                      ),
                      DecoratedBox(
                        decoration: ShapeDecoration(
                          color: scheme.surface.withValues(alpha: 0.78),
                          shape: AppShape.full,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          child: Text(
                            versionLabel,
                            style: AppTextStyle.caption2.of(context, emphasized: true).copyWith(
                                  color: scheme.onSurface,
                                  fontFeatures: kTabularFigures,
                                ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  AppStyle.vGap4,
                  Text(
                    '我就默默看你表演',
                    style: AppTextStyle.subheadline.of(context).copyWith(
                          color: scheme.onPrimaryContainer.withValues(alpha: 0.8),
                        ),
                  ),
                ],
              ),
            ),
            GlyphIcon(
              Glyphs.chevronForward,
              size: 18,
              color: scheme.onPrimaryContainer.withValues(alpha: 0.75),
            ),
          ],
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
    final scheme = context.colorScheme;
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
            return PressSurface(
              fill: SurfaceLevel.card.colorOf(scheme),
              shape: AppShape.all(AppCorner.listGroup - 4),
              onPressed: () {
                AppHaptics.selection();
                item.onTap();
              },
              clipsChild: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        color: scheme.secondaryContainer,
                        shape: AppShape.all(12),
                      ),
                      child: SizedBox.square(
                        dimension: 40,
                        child: Center(
                          child: Icon(
                            item.icon,
                            size: 20,
                            color: scheme.onSecondaryContainer,
                          ),
                        ),
                      ),
                    ),
                    AppStyle.hGap12,
                    Expanded(
                      child: Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.subheadline.of(context, emphasized: true).copyWith(color: scheme.onSurface),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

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
    final scheme = context.colorScheme;
    return PressSurface(
      fill: AppPalette.transparent,
      shape: AppShape.none,
      onPressed: onTap,
      child: ListRow(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: DecoratedBox(
          decoration: ShapeDecoration(
            color: scheme.surfaceContainerHigh,
            shape: AppShape.all(10),
          ),
          child: SizedBox.square(
            dimension: 34,
            child: Center(
              child: Icon(icon, size: 18, color: scheme.onSurfaceVariant),
            ),
          ),
        ),
        title: Text(
          title,
          style: AppTextStyle.subheadline.of(context).copyWith(
                color: scheme.onSurface,
              ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (trailingText != null) ...[
              Text(
                trailingText!,
                style: AppTextStyle.caption1.of(context).copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: kTabularFigures,
                    ),
              ),
              AppStyle.hGap4,
            ],
            GlyphIcon(
              Glyphs.chevronForward,
              size: 16,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
