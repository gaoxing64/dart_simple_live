import 'package:flutter/widgets.dart';
import 'package:lottie/lottie.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';

class AppEmptyWidget extends StatelessWidget {
  final Function()? onRefresh;
  const AppEmptyWidget({this.onRefresh, super.key});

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
                'assets/lotties/empty.json',
                width: 180,
                height: 180,
                repeat: false,
              ),
              Text(
                '这里什么都没有',
                textAlign: TextAlign.center,
                style: AppTextStyle.subheadline.of(context).copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
              if (onRefresh != null) ...[
                AppStyle.vGap12,
                FilledButton.icon(
                  onPressed: onRefresh == null ? null : () => onRefresh!(),
                  icon: const Icon(AppIcons.refresh, size: 18),
                  label: const Text('刷新试试'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
