import 'package:flutter/widgets.dart';
import 'package:livecore/livecore.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/widgets/net_image.dart';

class SuperChatCard extends StatefulWidget {
  final LiveSuperChatMessage message;
  const SuperChatCard(
    this.message, {
    super.key,
  });

  @override
  State<SuperChatCard> createState() => _SuperChatCardState();
}

class _SuperChatCardState extends State<SuperChatCard> {
  static const Color _darkText = Color(0xFF333333);

  int _remainSeconds() {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final end = widget.message.endTime.millisecondsSinceEpoch ~/ 1000;
    return (end - now).clamp(0, 7200);
  }

  @override
  Widget build(BuildContext context) {
    final remain = _remainSeconds();
    return ClipRSuperellipse(
      borderRadius: AppRadius.md,
      child: ColoredBox(
        color: Utils.convertHexColor(widget.message.backgroundColor),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  NetImage(
                    widget.message.face,
                    width: 44,
                    height: 44,
                    borderRadius: 22,
                  ),
                  AppStyle.hGap12,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          widget.message.userName,
                          style: AppTextStyle.subheadline.of(context, emphasized: true).copyWith(color: _darkText),
                        ),
                        Text(
                          '￥${widget.message.price}',
                          style: AppTextStyle.caption1.of(context, emphasized: true).copyWith(
                                color: _darkText.withValues(alpha: 0.7),
                                fontFeatures: kTabularFigures,
                              ),
                        ),
                      ],
                    ),
                  ),
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: AppPalette.black.withValues(alpha: 0.08),
                      shape: AppShape.full,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      child: Text(
                        '${remain}s',
                        style: AppTextStyle.caption1.of(context, emphasized: true).copyWith(
                              color: _darkText.withValues(alpha: 0.78),
                              fontFeatures: kTabularFigures,
                            ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ColoredBox(
              color: Utils.convertHexColor(widget.message.backgroundBottomColor),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: SelectableText(
                  widget.message.message,
                  style: AppTextStyle.subheadline.of(context).copyWith(color: AppPalette.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
