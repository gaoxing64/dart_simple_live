import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/models/db/account.dart';
import 'package:simple_live_app/widgets/net_image.dart';

class SiteSettingCard extends StatelessWidget {
  final Account account;
  final Function() onTap;

  const SiteSettingCard(this.account, {super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final site = Sites.allSites[account.siteId]!;
    final logined = account.isActive;
    return PressSurface(
      fill: AppPalette.transparent,
      shape: AppShape.none,
      onPressed: () => onTap(),
      child: ListRow(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: logined && account.avatar?.isNotEmpty == true
            ? NetImage(account.avatar!, width: 40, height: 40, borderRadius: 20)
            : Image.asset(site.logo, width: 36, height: 36),
        title: Text(
          site.name,
          style: AppTextStyle.subheadline.of(context, emphasized: true).copyWith(color: scheme.onSurface),
        ),
        subtitle: Text(
          logined ? account.userName.orPlaceholder('已登录') : '未登录',
          style: AppTextStyle.caption1.of(context).copyWith(
                color: scheme.onSurfaceVariant,
              ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: ShapeDecoration(
                color: logined ? scheme.primaryContainer : scheme.surfaceContainerHighest,
                shape: AppShape.full,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                child: Text(
                  logined ? '已登录' : '未登录',
                  maxLines: 1,
                  softWrap: false,
                  style: AppTextStyle.caption2.of(context, emphasized: true).copyWith(
                        color: logined ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                      ),
                ),
              ),
            ),
            AppStyle.hGap8,
            logined
                ? Icon(
                    AppIcons.logout,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  )
                : GlyphIcon(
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
