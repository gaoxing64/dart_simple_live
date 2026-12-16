import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/models/db/account.dart';
import 'package:simple_live_app/widgets/net_image.dart';

/// 账号设置项：展示账号信息与登录状态胶囊。
class SiteSettingCard extends StatelessWidget {
  final Account account;
  final Function() onTap;

  const SiteSettingCard(this.account, {super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final site = Sites.allSites[account.siteId]!;
    final logined = account.isActive;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: logined && account.avatar?.isNotEmpty == true
          ? NetImage(account.avatar!, width: 40, height: 40, borderRadius: 20)
          : Image.asset(site.logo, width: 36, height: 36),
      title: Text(
        site.name,
        style: TextStyle(fontWeight: FontWeight.w500, color: scheme.onSurface),
      ),
      subtitle: Text(
        logined ? account.userName.orPlaceholder('已登录') : "未登录",
        style: TextStyle(color: scheme.onSurfaceVariant),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: logined ? scheme.primaryContainer : scheme.surfaceContainerHighest,
              borderRadius: M3EShape.radiusFull,
            ),
            child: Text(
              logined ? "已登录" : "未登录",
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: logined ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
              ),
            ),
          ),
          AppStyle.hGap8,
          Icon(
            logined ? Icons.logout_rounded : Icons.chevron_right_rounded,
            size: 20,
            color: scheme.onSurfaceVariant,
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}
