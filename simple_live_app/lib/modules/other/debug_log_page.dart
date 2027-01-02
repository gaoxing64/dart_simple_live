import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:path_provider/path_provider.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';

class DebugLogPage extends StatelessWidget {
  const DebugLogPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PrismPageScaffold(
      title: "Log",
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 4),
          child: TonalButtonTheme(
            glass: LiquidGlassScope.of(context),
            size: TonalButtonSize.bar,
            child: TonalButtonGroup(
              size: TonalButtonSize.bar,
              children: [
                IconButton(
                  tooltip: "导出日志",
                  onPressed: () async {
                    var msg = Log.debugLogs
                        .map((x) => "${x.datetime}\r\n${LogSanitizer.redactText(x.content)}")
                        .join('\r\n\r\n');
                    var tempDir = await getTemporaryDirectory();
                    var exportDir = Directory('${tempDir.path}/debug_log_exports');
                    if (await exportDir.exists()) {
                      await exportDir.delete(recursive: true).catchError((_) => exportDir);
                    }
                    await exportDir.create(recursive: true);
                    var logFile = File('${exportDir.path}/${DateTime.now().millisecondsSinceEpoch}.log');
                    await logFile.writeAsString(msg);
                    SharePlus.instance.share(ShareParams(files: [XFile(logFile.path)]));
                  },
                  icon: const Icon(AppIcons.save, size: 20),
                ),
                IconButton(
                  tooltip: "清空日志",
                  onPressed: () {
                    Log.debugLogs.clear();
                  },
                  icon: const Icon(AppIcons.clearAll, size: 20),
                ),
              ],
            ),
          ),
        ),
      ],
      body: Obx(
        () => ListView.separated(
          itemCount: Log.debugLogs.length,
          separatorBuilder: (_, i) => AppStyle.divider,
          padding: EdgeInsets.fromLTRB(
            12,
            12,
            12,
            BottomPadding.of(context, minimum: 12),
          ),
          itemBuilder: (_, i) {
            var item = Log.debugLogs[i];
            return SelectableText(
              "${item.datetime.formattedLogDateTime()}\r\n${item.content}",
              style: TextStyle(
                color: item.color,
                fontSize: 12,
              ),
            );
          },
        ),
      ),
    );
  }
}
