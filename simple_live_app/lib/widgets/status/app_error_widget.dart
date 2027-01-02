import 'package:flutter/widgets.dart';
import 'package:lottie/lottie.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/ui_essentials.dart';

class AppErrorWidget extends StatelessWidget {
  final Function()? onRefresh;
  final String errorMsg;
  const AppErrorWidget({this.errorMsg = '', this.onRefresh, super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Center(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onRefresh,
        child: Padding(
          padding: AppStyle.edgeInsetsA20,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LottieBuilder.asset(
                'assets/lotties/error.json',
                width: 220,
                repeat: false,
              ),
              if (errorMsg.isUsable)
                Text(
                  errorMsg.trim(),
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.caption1.of(context).copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
              if (onRefresh != null) ...[
                AppStyle.vGap12,
                FilledButton.icon(
                  onPressed: onRefresh == null ? null : () => onRefresh!(),
                  icon: const Icon(AppIcons.refresh, size: 18),
                  label: const Text('点击刷新'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
