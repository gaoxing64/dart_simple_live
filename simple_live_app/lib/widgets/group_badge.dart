import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';

class GroupBadge extends StatelessWidget {
  final List<String> names;
  final double maxWidth;

  const GroupBadge({
    required this.names,
    this.maxWidth = 160,
    super.key,
  });

  static const double _kFontSize = 11;
  static const EdgeInsets _kPadding = EdgeInsets.symmetric(horizontal: 8, vertical: 3);

  @override
  Widget build(BuildContext context) {
    final visible = [
      for (final name in names)
        if (name.trim().isNotEmpty) name.trim(),
    ];
    if (visible.isEmpty) {
      return const SizedBox.shrink();
    }
    final scheme = context.colorScheme;
    final textStyle = AppTextStyle.custom(
      context,
      size: _kFontSize,
      leading: _kFontSize * 1.2,
      weight: FontWeight.w600,
    ).copyWith(color: scheme.onSecondaryContainer);
    final extra = visible.length - 1;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Semantics(
        label: "分组 ${visible.join('、')}",
        child: ExcludeSemantics(
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 2,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: scheme.secondaryContainer.withValues(alpha: 0.9),
                shape: AppShape.full,
              ),
              child: Padding(
                padding: _kPadding,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        visible.first,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: textStyle,
                      ),
                    ),
                    if (extra > 0) ...[
                      AppStyle.hGap4,
                      Text(
                        '+$extra',
                        maxLines: 1,
                        softWrap: false,
                        style: textStyle.copyWith(fontFeatures: kTabularFigures),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
