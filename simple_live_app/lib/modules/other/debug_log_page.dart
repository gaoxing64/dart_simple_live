import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';

class DebugLogPage extends StatelessWidget {
  const DebugLogPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Log"),
        actions: [
          IconButton(
            tooltip: "导出日志",
            onPressed: () async {
              var msg =
                  Log.debugLogs.map((x) => "${x.datetime}\r\n${LogSanitizer.redactText(x.content)}").join('\r\n\r\n');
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
            icon: const Icon(Icons.save),
          ),
          IconButton(
            tooltip: "清空日志",
            onPressed: () {
              Log.debugLogs.clear();
            },
            icon: const Icon(Icons.clear_all),
          ),
        ],
      ),
      body: Obx(
        () => ListView.separated(
          itemCount: Log.debugLogs.length,
          separatorBuilder: (_, i) => const Divider(),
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
