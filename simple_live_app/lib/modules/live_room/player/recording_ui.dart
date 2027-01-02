/// 直播录制交互 UI：首次选择弹窗、确认退出弹窗、常驻状态标识、控制条面板与文件导出抽屉。
library;

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_dialogs.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/models/layout/live_room_panel_layout.dart';
import 'package:simple_live_app/services/recording/recording_models.dart';
import 'package:simple_live_app/services/recording/recording_service.dart';
import 'package:simple_live_app/services/recording/recording_storage.dart';

/// 首次录制和设置页共用同一份录制内容与弹幕格式选项。
class RecordingContentDropdown extends StatelessWidget {
  const RecordingContentDropdown({
    super.key,
    required this.value,
    required this.onChanged,
    this.allowReset = false,
  });

  final RecordingContentMode? value;
  final ValueChanged<RecordingContentMode?> onChanged;
  final bool allowReset;

  @override
  Widget build(BuildContext context) {
    final items = <int, String>{
      if (allowReset) -1: '下次录制时询问',
      for (final mode in RecordingContentMode.values) mode.storageValue: mode.label,
    };
    final current = value?.storageValue ?? (allowReset ? -1 : RecordingContentMode.videoAndDanmaku.storageValue);
    return PopupAnchor(
      bare: true,
      placement: PopupPlacement.overAnchorStart,
      targetBuilder: (open) => PressSurface(
        fill: context.colorScheme.surfaceContainerHigh,
        shape: AppShape.all(AppCorner.sm),
        onPressed: open,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  items[current] ?? items.values.first,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(AppIcons.keyboardArrowDownRounded, size: 18),
            ],
          ),
        ),
      ),
      popupBuilder: (_) => PopupMenu(
        items: [
          for (final entry in items.entries)
            PopupMenuItem(
              label: entry.value,
              checked: entry.key == current,
              onPressed: () => onChanged(RecordingContentMode.fromStorageValue(entry.key)),
            ),
        ],
      ),
    );
  }
}

/// 首次录制弹窗：显示房间、当前清晰度、目标目录与录制内容。
/// 取消返回 null（不创建文件、不保存偏好）。
Future<RecordingContentMode?> showRecordingStartChoiceDialog({
  required BuildContext context,
  required String roomTitle,
  required String anchorName,
  required String qualityLabel,
  required String targetDirectory,
}) async {
  var selected = RecordingContentMode.videoAndDanmaku;
  final result = await showFloatingDialog<RecordingContentMode>(
    context: context,
    child: StatefulBuilder(
      builder: (context, setState) {
        final scheme = context.colorScheme;
        return AlertDialog(
          title: '开始录制直播',
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(selected),
              child: const Text('开始录制'),
            ),
          ],
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    roomTitle.isNotEmpty ? roomTitle : anchorName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.subheadline.of(context, emphasized: true),
                  ),
                  AppStyle.vGap4,
                  Text(
                    '主播：$anchorName · 清晰度：${qualityLabel.isNotEmpty ? qualityLabel : "当前源"}',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  AppStyle.vGap12,
                  Text('录制内容', style: AppTextStyle.footnote.of(context, emphasized: true)),
                  AppStyle.vGap4,
                  RecordingContentDropdown(
                    value: selected,
                    onChanged: (mode) {
                      if (mode != null) setState(() => selected = mode);
                    },
                  ),
                  AppStyle.vGap4,
                  Text(
                    switch (selected) {
                      RecordingContentMode.videoAndDanmaku => '另存同名 XML，供支持弹幕的播放器使用',
                      RecordingContentMode.videoAndAss => '另存同名 ASS 字幕，可在支持 ASS 的播放器中加载',
                      RecordingContentMode.videoOnly => '仅保留原始音视频，不保存弹幕',
                    },
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                  AppStyle.vGap8,
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(AppCorner.sm),
                    ),
                    child: Text(
                      '保存位置：$targetDirectory',
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  AppStyle.vGap8,
                  Text(
                    '选择会被记住，下次点击录制直接开始；可在「播放设置 → 直播录制」中修改。',
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
  return result;
}

/// 停止确认框：返回 true 表示用户选择「停止并保存」，false 表示「继续录制」。
Future<bool> showRecordingStopConfirmDialog({
  required String anchorName,
  required Duration elapsed,
  String title = '正在录制直播',
  String reasonHint = '离开或切换前需要停止录制并保存当前分段。',
}) async {
  return Utils.showAlertDialog(
    '正在录制「$anchorName」（已录 ${formatRecordingDuration(elapsed)}）。\n$reasonHint',
    title: title,
    confirm: '停止并保存',
    cancel: '继续录制',
  );
}

/// 在其他房间点击录制时的互斥提示：允许一键定位到正在录制的那一路。
Future<bool> showRecordingBusyDialog({
  required RecordingTargetIdentity target,
  required Duration elapsed,
  required bool canLocate,
}) async {
  final ctx = AppRouter.context;
  final result = await showFloatingDialog<bool>(
    context: ctx,
    child: Builder(
      builder: (dialogContext) => AlertDialog(
        title: '同时仅支持录制一个房间',
        actions: [
          if (canLocate)
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('定位到该路'),
            ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('知道了'),
          ),
        ],
        child: Text(
          '当前正在录制「${target.displayAnchor}」（已录 ${formatRecordingDuration(elapsed)}）。\n'
          '请先停止当前录制，再录制其他房间。',
        ),
      ),
    ),
  );
  return result ?? false;
}

/// 录制完成提示：包含分段数、保存摘要。
void showRecordingCompletedNotice(RecordingSessionSnapshot snapshot) {
  final segs = snapshot.completedSegments;
  final okCount = segs.where((s) => s.videoOk).length;
  final paired = segs.where((s) => s.hasPairedDanmaku);
  final reason = snapshot.lastStopReason?.label ?? '录制已结束';
  final summary = paired.isNotEmpty
      ? '$reason（已保存 $okCount 段视频、${paired.length} 份 ${paired.first.danmakuFormat!.label}）'
      : '$reason（已保存 $okCount 段视频）';

  if (segs.isEmpty) {
    AppOverlay.showToast(snapshot.lastError ?? reason);
    return;
  }
  AppOverlay.showToast('录制已保存：$summary');
}

/// 常驻小型录制状态标识（红点 + 等宽时长 + 文字状态，不单靠颜色传递状态）。
class RecordingStatusBadge extends StatelessWidget {
  const RecordingStatusBadge({
    super.key,
    required this.tileId,
    this.compact = false,
    this.onTap,
  });

  final int tileId;
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<RecordingService>()) {
      return const SizedBox.shrink();
    }
    final service = RecordingService.instance;
    return Obx(() {
      final snap = service.snapshot.value;
      if (!snap.isRecordingTile(tileId)) {
        return const SizedBox.shrink();
      }
      final dotColor = switch (snap.state) {
        RecordingState.recording => const Color(0xFFFF4D4F),
        RecordingState.preparing || RecordingState.finalizing => const Color(0xFFFFB020),
        RecordingState.waitingRecovery => const Color(0xFFFF9800),
        _ => AppPalette.grey,
      };
      final text = snap.badgeLabel;
      if (text.isEmpty) return const SizedBox.shrink();
      return GestureDetector(
        key: const ValueKey('recording-status-badge'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap ?? () => showRecordingControlSheet(),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 6 : 8,
            vertical: compact ? 3 : 4,
          ),
          decoration: BoxDecoration(
            color: const Color(0xCC111111),
            borderRadius: BorderRadius.circular(AppCorner.full),
            border: Border.all(color: AppPalette.white24, width: 0.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: compact ? 6 : 7,
                height: compact ? 6 : 7,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppPalette.white,
                    fontSize: compact ? 10 : 11,
                    fontWeight: FontWeight.w600,
                    fontFeatures: kTabularFigures,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}

bool _viewportUsesRightPanel() {
  final ctx = AppRouter.maybeContext;
  return ctx != null && usesRightPanelForViewport(MediaQuery.sizeOf(ctx));
}

/// 正在录制时的控制面板（显示目标房间、段号、文件大小、弹幕状态与「停止并保存」）。
void showRecordingControlSheet({
  bool? rightPanel,
  double? matchWidth,
  double? bottomSheetMaxHeight,
}) {
  if (!Get.isRegistered<RecordingService>()) return;
  final service = RecordingService.instance;
  final useRight = rightPanel ?? _viewportUsesRightPanel();
  void openRecordings() {
    if (!useRight) AppRouter.pop();
    showRecordingsSheet(
      rightPanel: useRight,
      matchWidth: matchWidth,
      bottomSheetMaxHeight: bottomSheetMaxHeight,
    );
  }

  Future<void> dismiss() async {
    if (useRight) {
      await Utils.hideRightDialogAsync();
    } else {
      AppRouter.pop();
    }
  }

  final body = Obx(() {
    final snap = service.snapshot.value;
    if (!snap.isActive || snap.target == null) {
      return ListView(
        shrinkWrap: true,
        padding: AppStyle.edgeInsetsA16,
        children: [
          const Text('当前没有正在进行的录制任务。'),
          AppStyle.vGap12,
          FilledButton(
            onPressed: openRecordings,
            child: const Text('查看已保存文件'),
          ),
        ],
      );
    }
    final target = snap.target!;
    return ListView(
      shrinkWrap: true,
      padding: AppStyle.edgeInsetsA16,
      children: [
        Text(
          target.displayAnchor,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        AppStyle.vGap4,
        Text(target.displayTitle, maxLines: 2, overflow: TextOverflow.ellipsis),
        AppStyle.vGap12,
        _infoRow('状态', snap.state.displayLabel),
        _infoRow(
          '当前分段',
          '第 ${snap.segmentIndex.clamp(1, 999)} 段（已完成 ${snap.completedSegments.length} 段）',
        ),
        _infoRow('有效时长', formatRecordingDuration(snap.elapsed)),
        _infoRow('当前大小', formatRecordingBytes(snap.currentSegmentBytes)),
        _infoRow('封装格式', snap.container?.label ?? '待确认'),
        _infoRow(
          '弹幕保存',
          snap.contentMode == RecordingContentMode.videoOnly
              ? '仅视频'
              : '${snap.contentMode?.danmakuFormat?.label ?? ''} ${snap.danmakuHealth.displayLabel}（已录 ${snap.danmakuCount} 条）',
        ),
        if (snap.storageWarning != null) ...[
          AppStyle.vGap8,
          Text(
            snap.storageWarning!,
            style: const TextStyle(color: AppPalette.orangeAccent, fontSize: 12),
          ),
        ],
        AppStyle.vGap16,
        Row(
          children: [
            Expanded(
              child: TextButton(
                onPressed: openRecordings,
                child: const Text('查看文件'),
              ),
            ),
            AppStyle.hGap12,
            Expanded(
              child: PressSurface(
                fill: const Color(0xFFD93025),
                shape: AppShape.full,
                onPressed: () async {
                  await dismiss();
                  await service.stopRecording(
                    reason: RecordingStopReason.userStopped,
                  );
                },
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Center(
                    child: Text(
                      '停止并保存',
                      style: TextStyle(color: AppPalette.white, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  });
  if (useRight) {
    Utils.showRightDialog(
      title: '当前录制',
      width: kDefaultLiveRoomRightPanelWidth,
      matchWidth: matchWidth,
      child: body,
    );
  } else {
    AppDialogs.showAdaptiveSheet(
      title: '当前录制',
      maxHeight: bottomSheetMaxHeight,
      child: body,
    );
  }
}

Widget _infoRow(String label, String value) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        SizedBox(
          width: 76,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: AppPalette.grey),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 13, fontFeatures: kTabularFigures),
          ),
        ),
      ],
    ),
  );
}

/// App 内已保存/已恢复录像文件入口：桌面打开目录/外部播放，移动端单文件或成对导出/分享。
void showRecordingsSheet({
  bool rightPanel = false,
  double? matchWidth,
  double? bottomSheetMaxHeight,
}) {
  if (!Get.isRegistered<RecordingService>()) return;
  final service = RecordingService.instance;
  final isDesktop = Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  final body = Obx(() {
    final items = service.savedSegments;
    if (items.isEmpty) {
      return ListView(
        shrinkWrap: true,
        padding: AppStyle.edgeInsetsA16,
        children: [
          const Text('暂无本次会话保存或恢复的录像文件。'),
          if (!isDesktop) ...[
            AppStyle.vGap8,
            const Text(
              '移动端录制文件保存在应用持久文档目录中，重要文件请及时导出或分享。',
              style: TextStyle(fontSize: 12, color: AppPalette.grey),
            ),
          ],
        ],
      );
    }
    return ListView.separated(
      padding: AppStyle.edgeInsetsA12,
      itemCount: items.length,
      separatorBuilder: (_, __) => AppStyle.vGap8,
      itemBuilder: (context, index) {
        final seg = items[index];
        final fileName = p.basename(seg.videoPath);
        final tags = <String>[
          seg.container.label,
          formatRecordingDuration(seg.duration),
          formatRecordingBytes(seg.videoBytes),
          if (seg.hasPairedDanmaku) '含 ${seg.danmakuFormat!.label}(${seg.danmakuCount}条)',
          if (seg.danmakuExpected && !seg.danmakuOk) '弹幕异常',
          if (seg.recovered) '已恢复',
          if (!seg.videoOk) '待处理',
        ];
        return Card(
          radius: AppCorner.md,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${seg.anchorName} · 第${seg.segmentIndex.toString().padLeft(3, '0')}段',
                  style: AppTextStyle.subheadline.of(context, emphasized: true),
                ),
                AppStyle.vGap4,
                Text(
                  fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppPalette.grey),
                ),
                AppStyle.vGap4,
                Text(
                  tags.join(' · '),
                  style: const TextStyle(
                    fontSize: 12,
                    fontFeatures: kTabularFigures,
                  ),
                ),
                if (seg.errorMessage != null && seg.errorMessage!.isNotEmpty) ...[
                  AppStyle.vGap4,
                  Text(
                    seg.errorMessage!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppPalette.orangeAccent,
                    ),
                  ),
                ],
                AppStyle.vGap8,
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (isDesktop) ...[
                      TextButton(
                        onPressed: () async {
                          final ok = await RecordingStorage.revealInFileManager(
                            seg.videoPath,
                          );
                          if (!ok) AppOverlay.showToast('无法打开目录');
                        },
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(AppIcons.folderOpenOutlined, size: 16),
                            SizedBox(width: 4),
                            Text('打开目录'),
                          ],
                        ),
                      ),
                      FilledButton(
                        onPressed: seg.videoOk
                            ? () async {
                                final ok = await RecordingStorage.openVideoExternally(
                                  seg.videoPath,
                                );
                                if (!ok) AppOverlay.showToast('无法用外部程序打开');
                              }
                            : null,
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(AppIcons.playArrowRounded, size: 16),
                            SizedBox(width: 4),
                            Text('外部播放'),
                          ],
                        ),
                      ),
                    ] else ...[
                      FilledButton(
                        onPressed: () async {
                          final res = await service.storage.exportSegment(
                            segment: seg,
                            includeDanmaku: seg.hasPairedDanmaku,
                            requestPermission: Platform.isAndroid ? Utils.checkStorgePermission : null,
                          );
                          AppOverlay.showToast(
                            res.message ?? (res.allOk ? '导出成功' : '导出失败'),
                          );
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(AppIcons.saveAltOutlined, size: 16),
                            const SizedBox(width: 4),
                            Text(seg.hasPairedDanmaku ? '成对导出' : '导出视频'),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          final ok = await RecordingStorage.shareSegment(
                            seg,
                            includeDanmaku: seg.hasPairedDanmaku,
                          );
                          if (!ok) AppOverlay.showToast('无法调用系统分享');
                        },
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(AppIcons.shareOutlined, size: 16),
                            SizedBox(width: 4),
                            Text('分享'),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  });
  if (rightPanel) {
    Utils.showRightDialog(
      title: '已保存录像',
      width: kDefaultLiveRoomRightPanelWidth,
      matchWidth: matchWidth,
      child: body,
    );
  } else {
    AppDialogs.showAdaptiveSheet(
      title: '已保存录像',
      maxHeight: bottomSheetMaxHeight,
      child: body,
    );
  }
}
