import 'package:livecore/livecore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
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
  int _remainSeconds() {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final end = widget.message.endTime.millisecondsSinceEpoch ~/ 1000;
    return (end - now).clamp(0, 7200);
  }

  @override
  Widget build(BuildContext context) {
    final remain = _remainSeconds();
    return ClipRRect(
      borderRadius: M3EShape.radiusLarge,
      child: Container(
        decoration: BoxDecoration(
          color: Utils.convertHexColor(widget.message.backgroundColor),
        ),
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
                          style: const TextStyle(
                            color: AppColors.black333,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          "￥${widget.message.price}",
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.black333.withValues(alpha: 0.7),
                            fontFeatures: kTabularFigures,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.08),
                      borderRadius: M3EShape.radiusFull,
                    ),
                    child: Text(
                      "${remain}s",
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.black333.withValues(alpha: 0.78),
                        fontFeatures: kTabularFigures,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: Utils.convertHexColor(widget.message.backgroundBottomColor),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: SelectableText(
                widget.message.message,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
