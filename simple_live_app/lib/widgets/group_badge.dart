import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';

/// 关注分组的小胶囊：只展示，不参与任何手势。
///
/// 样式采用 M3 Expressive 全圆角胶囊，与 `LiveRoomCard` 右下角人气胶囊同口径。
class GroupBadge extends StatelessWidget {
  final List<String> names;

  /// 胶囊整体宽度上限。
  final double maxWidth;

  const GroupBadge({
    required this.names,
    this.maxWidth = 160,
    super.key,
  });

  static const double _kFontSize = 11;
  static const EdgeInsets _kPadding = EdgeInsets.symmetric(horizontal: 8, vertical: 3);
  static const TextStyle _kTextStyle = TextStyle(
    fontSize: _kFontSize,
    height: 1.2,
    fontWeight: FontWeight.w600,
  );

  @override
  Widget build(BuildContext context) {
    final visible = [
      for (final name in names)
        if (name.trim().isNotEmpty) name.trim(),
    ];
    if (visible.isEmpty) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    final textStyle = _kTextStyle.copyWith(color: scheme.onSecondaryContainer);
    final extra = visible.length - 1;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Semantics(
        label: "分组 ${visible.join('、')}",
        child: ExcludeSemantics(
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 2,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.secondaryContainer.withValues(alpha: 0.88),
                borderRadius: M3EShape.radiusFull,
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
                        "+$extra",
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
