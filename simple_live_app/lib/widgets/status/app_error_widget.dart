import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/ui_essentials.dart';

class AppErrorWidget extends StatelessWidget {
  final Function()? onRefresh;
  final String errorMsg;
  const AppErrorWidget({this.errorMsg = "", this.onRefresh, super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
              if (onRefresh != null) ...[
                AppStyle.vGap12,
                FilledButton.tonalIcon(
                  onPressed: onRefresh,
                  icon: const Icon(Remix.refresh_line, size: 18),
                  label: const Text("点击刷新"),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
