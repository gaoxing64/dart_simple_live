import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/utils/url_parse.dart';
import 'package:simple_live_app/routes/app_navigation.dart';

class ParseController extends GetxController {
  final TextEditingController roomJumpToController = TextEditingController();
  final TextEditingController getUrlController = TextEditingController();

  void jumpToRoom(String e) async {
    if (e.isEmpty) {
      AppOverlay.showToast("链接不能为空");
      return;
    }
    // 隐藏键盘
    FocusManager.instance.primaryFocus?.unfocus();

    var parseResult = await UrlParse.instance.parse(e);
    if (parseResult.isEmpty || parseResult.first == "") {
      AppOverlay.showToast("无法解析此链接");
      return;
    }

    // 延迟200ms跳转，等待键盘隐藏
    Future.delayed(const Duration(milliseconds: 200), () {
      Site site = parseResult[1];
      AppNavigator.toLiveRoomDetail(site: site, roomId: parseResult.first);
    });
  }

  void getPlayUrl(String e) async {
    if (e.isEmpty) {
      AppOverlay.showToast("链接不能为空");
      return;
    }
    var parseResult = await UrlParse.instance.parse(e);
    if (parseResult.isEmpty || parseResult.first == "") {
      AppOverlay.showToast("无法解析此链接");
      return;
    }
    Site site = parseResult[1];
    try {
      AppOverlay.showLoading(msg: "");
      var detail = await site.liveSite.getRoomDetail(roomId: parseResult.first);
      var qualites = await site.liveSite.getPlayQualities(detail: detail);
      AppOverlay.dismissLoading();
      if (qualites.isEmpty) {
        AppOverlay.showToast("读取直链失败,无法读取清晰度");
        return;
      }
      final ctx = AppRouter.context;
      var result = await showFloatingDialog(
        context: ctx,
        child: Builder(
          builder: (dialogContext) => AlertDialog(
            title: "选择清晰度",
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text("取消"),
              ),
            ],
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: qualites
                  .map(
                    (q) => Card(
                      radius: AppCorner.xl,
                      onPressed: () => Navigator.of(dialogContext).pop(q),
                      child: ListRow(
                        title: Text(q.quality, textAlign: TextAlign.center),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
      );
      if (result == null) {
        return;
      }
      AppOverlay.showLoading(msg: "");
      var playUrl = await site.liveSite.getPlayUrls(detail: detail, quality: result);
      AppOverlay.dismissLoading();
      final ctx2 = AppRouter.context;
      await showFloatingDialog<void>(
        context: ctx2,
        child: Builder(
          builder: (dialogContext) => AlertDialog(
            title: "选择线路",
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text("关闭"),
              ),
            ],
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < playUrl.urls.length; i++)
                  Card(
                    radius: AppCorner.xl,
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: playUrl.urls[i]));
                      Navigator.of(dialogContext).pop();
                      AppOverlay.showToast("已复制直链");
                    },
                    child: ListRow(
                      title: Text("线路${i + 1}"),
                      subtitle: Text(
                        playUrl.urls[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      AppOverlay.showToast("读取直链失败");
    } finally {
      AppOverlay.dismissLoading();
    }
  }
}
