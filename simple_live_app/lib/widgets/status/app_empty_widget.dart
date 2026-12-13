import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';

class AppEmptyWidget extends StatelessWidget {
  final Function()? onRefresh;
  const AppEmptyWidget({this.onRefresh, super.key});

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
                'assets/lotties/empty.json',
                width: 180,
                height: 180,
                repeat: false,
              ),
              Text(
                "这里什么都没有",
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
              if (onRefresh != null) ...[
                AppStyle.vGap12,
                FilledButton.tonalIcon(
                  onPressed: onRefresh,
                  icon: const Icon(Remix.refresh_line, size: 18),
                  label: const Text("刷新试试"),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
