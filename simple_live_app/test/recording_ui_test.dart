import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/modules/live_room/player/live_time_shift.dart';
import 'package:simple_live_app/modules/live_room/player/recording_ui.dart';
import 'package:simple_live_app/services/recording/recording_models.dart';
import 'package:simple_live_app/services/recording/recording_service.dart';

void main() {
  setUp(() {
    Get.testMode = true;
  });

  tearDown(() {
    Get.reset();
  });

  testWidgets('首次录制弹窗支持取消、选择仅视频与视频和弹幕', (tester) async {
    RecordingContentMode? chosen;
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                chosen = await showRecordingStartChoiceDialog(
                  context: context,
                  roomTitle: '测试直播标题',
                  anchorName: '测试主播',
                  qualityLabel: '原画',
                  targetDirectory: r'C:\Videos\Golive\Recordings',
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    // 取消不返回偏好
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('开始录制直播'), findsOneWidget);
    expect(find.text('视频和弹幕'), findsOneWidget);
    expect(find.text('仅视频'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(chosen, isNull);

    // 选择仅视频
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('仅视频'));
    await tester.pump();
    await tester.tap(find.text('开始录制'));
    await tester.pumpAndSettle();
    expect(chosen, RecordingContentMode.videoOnly);
  });

  testWidgets('停止确认框区分继续录制与停止并保存', (tester) async {
    bool? confirmed;
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: ElevatedButton(
            onPressed: () async {
              confirmed = await showRecordingStopConfirmDialog(
                anchorName: '主播B',
                elapsed: const Duration(minutes: 2, seconds: 5),
              );
            },
            child: const Text('ask'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('ask'));
    await tester.pumpAndSettle();
    expect(find.textContaining('主播B'), findsOneWidget);
    expect(find.textContaining('02:05'), findsOneWidget);
    await tester.tap(find.text('继续录制'));
    await tester.pumpAndSettle();
    expect(confirmed, isFalse);

    await tester.tap(find.text('ask'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('停止并保存'));
    await tester.pumpAndSettle();
    expect(confirmed, isTrue);
  });

  testWidgets('RecordingStatusBadge 仅在目标路显示并呈现文字状态', (tester) async {
    final service = Get.put(RecordingService(monitorInterval: const Duration(hours: 1)));
    service.snapshot.value = const RecordingSessionSnapshot(
      state: RecordingState.recording,
      target: RecordingTargetIdentity(
        tileId: 7,
        siteId: 'bilibili',
        siteName: '哔哩哔哩',
        roomId: '100',
        roomTitle: '直播中',
        anchorName: '主播B',
        qualityLabel: '原画',
        streamKind: RecordingStreamKind.flv,
        taskId: 't1',
      ),
      elapsed: Duration(seconds: 75),
      danmakuHealth: DanmakuRecordingHealth.disconnected,
    );

    await tester.pumpWidget(
      const GetMaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              RecordingStatusBadge(tileId: 7),
              RecordingStatusBadge(tileId: 8),
            ],
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('recording-status-badge')), findsOneWidget);
    expect(find.text('录制 01:15 · 弹幕已断开'), findsOneWidget);

    service.snapshot.value = const RecordingSessionSnapshot(
      state: RecordingState.waitingRecovery,
      target: RecordingTargetIdentity(
        tileId: 7,
        siteId: 'bilibili',
        siteName: '哔哩哔哩',
        roomId: '100',
        roomTitle: '直播中',
        anchorName: '主播B',
        qualityLabel: '原画',
        streamKind: RecordingStreamKind.flv,
        taskId: 't1',
      ),
      elapsed: Duration(seconds: 75),
    );
    await tester.pump();
    expect(find.text('等待重连 01:15'), findsOneWidget);
  });

  test('LiveTimeShiftController 在录制期间阻止拖动与回看', () async {
    var blockedCount = 0;
    var seekCount = 0;
    final ts = LiveTimeShiftController(
      read: () => (position: 100.0, ranges: [(start: 20.0, end: 100.0)]),
      seek: (_) async => seekCount++,
      reopen: () async {},
      play: () async {},
      tip: (_) {},
      onDrag: (_) {},
      clearDanmaku: () {},
      isSeekBlocked: () => true,
      onSeekBlocked: () => blockedCount++,
    );
    addTearDown(ts.dispose);
    ts.start(60);
    ts.sample();
    ts.beginDrag(50);
    expect(ts.dragging, isFalse);
    await ts.goLive();
    expect(seekCount, 0);
    expect(blockedCount, 2);
  });
}
