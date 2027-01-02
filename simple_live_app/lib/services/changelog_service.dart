import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:pub_semver/pub_semver.dart';

import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/services/local_storage_service.dart';

const Map<String, List<String>> kChangelog = {
  '2.0.3': [
    '新增抖音扫码登录，五个客户端保持一致的登录体验。',
    '开放 Twitch 平台直播入口，并改进解析判空与缓冲策略。',
    '加固敏感凭证加密与日志脱敏，完善 WebDAV 与设置同步鉴权。',
    '退出或切换账号时清空内存凭证与预取缓存，修复抖音刷新缓存失效问题。',
    '优化移动端底部抽屉、横屏操作与窄窗口下播放器控制条布局。',
  ],
  '2.0.2': [
    '窗口化、全屏、小窗和多开使用同一套 OSC 骨架，并可在播放中直接编辑。',
    'Android 车机与 iOS 外接显示会避开系统播放 HUD，减少两套控制层重叠。',
    '移动端系统画中画只保留视频画面，播放操作交给系统原生控件。',
    '精简默认控制项，弹幕开关并入弹幕设置，清晰度与线路合并为一个入口。',
  ],
};

List<String> unseenChanges({
  required String lastSeen,
  required String current,
  Map<String, List<String>> changelog = kChangelog,
}) {
  final lastSeenVersion = Version.parse(lastSeen);
  final currentVersion = Version.parse(current);
  final ordered = changelog.entries.toList()
    ..sort(
      (a, b) => Version.parse(a.key).compareTo(Version.parse(b.key)),
    );

  return [
    for (final entry in ordered)
      if (Version.parse(entry.key) > lastSeenVersion && Version.parse(entry.key) <= currentVersion) ...entry.value,
  ];
}

class ChangelogService extends GetxService {
  final Rxn<List<String>> unseen = Rxn<List<String>>();

  String? _currentVersion;
  bool _dialogOpen = false;

  Future<void> init() async {
    final current = Utils.packageInfo.version;
    _currentVersion = current;

    final lastSeen = LocalStorageService.instance.getNullValue<String>(
      LocalStorageService.kLastSeenVersion,
      null,
    );

    if (lastSeen == null) {
      if (AppSettingsController.instance.firstRun) {
        await LocalStorageService.instance.setValue(
          LocalStorageService.kLastSeenVersion,
          current,
        );
        return;
      }

      final changes = unseenChanges(
        lastSeen: '0.0.0',
        current: current,
      );
      unseen.value = changes.isEmpty ? null : changes;
      return;
    }

    Version? parsedCurrent;
    try {
      parsedCurrent = Version.parse(current);
    } on FormatException {
      return;
    }

    Version? parsedLast;
    try {
      parsedLast = Version.parse(lastSeen);
    } on FormatException {
      parsedLast = null;
    }
    if (parsedLast != null && parsedLast >= parsedCurrent) {
      return;
    }

    final effectiveLast = parsedLast == null ? '0.0.0' : lastSeen;
    final changes = unseenChanges(
      lastSeen: effectiveLast,
      current: current,
    );
    unseen.value = changes.isEmpty ? null : changes;
  }

  Future<void> showIfNeeded() async {
    final changes = unseen.value;
    if (changes == null || changes.isEmpty || _dialogOpen) {
      return;
    }

    _dialogOpen = true;
    try {
      final ctx = AppRouter.context;
      await showFloatingDialog<void>(
        context: ctx,
        dismissible: false,
        child: AlertDialog(
          title: '本次更新内容',
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('知道了'),
            ),
          ],
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final change in changes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('•  '),
                          Expanded(child: Text(change)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    } finally {
      _dialogOpen = false;
    }
    await dismiss();
  }

  Future<void> dismiss() async {
    final current = _currentVersion;
    if (current != null) {
      await LocalStorageService.instance.setValue(
        LocalStorageService.kLastSeenVersion,
        current,
      );
    }
    unseen.value = null;
  }
}
