import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/player/live_time_shift.dart';
import 'package:simple_live_app/modules/live_room/player/live_time_shift_bar.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';
import 'package:simple_live_app/modules/live_room/player/player_controller.dart';
import 'package:simple_live_app/services/stream_relay/stream_relay_service.dart';

class _PlaylistPlayer extends Fake implements Player {
  Playlist? opened;

  @override
  Future<void> open(Playable playable, {bool play = true}) async {
    opened = playable as Playlist;
  }
}

class _PlaylistRoom extends LiveRoomController {
  _PlaylistRoom() : super(pSite: Sites.allSites.values.first, pRoomId: '1');

  @override
  bool get useAndroidBilibiliPlayer => false;

  final _player = _PlaylistPlayer();

  @override
  _PlaylistPlayer get player => _player;
}

void main() {
  late LiveTimeShiftController c;
  late DateTime now;
  late CacheSample? data;
  late List<double> jumps;
  late List<String> events;
  late PlayerController controls;
  Completer<void>? pending;

  setUp(() {
    now = DateTime(2026);
    jumps = [];
    events = [];
    pending = null;
    data = (position: 100.0, ranges: [(start: 10.0, end: 100.0)]);
    controls = PlayerController();
    c = LiveTimeShiftController(
      read: () => data,
      seek: (s) async {
        jumps.add(s);
        await pending?.future;
      },
      play: () async => events.add('play'),
      reopen: () async => events.add('reopen'),
      tip: events.add,
      clearDanmaku: () => events.add('clear'),
      now: () => now,
      onDrag: controls.setDraggingTimeShift,
    );
  });

  tearDown(() {
    controls.hideControlsTimer?.cancel();
    c.dispose();
  });

  test('缓存停滞后重新打开原线路，保留播放列表和请求头', () async {
    Get.put(StreamRelayService());
    addTearDown(() => Get.reset());
    final room = _PlaylistRoom()
      ..currentLineIndex = 1
      ..playerUrls = ['https://a.example/live.flv', 'https://b.example/live.flv']
      ..playHeaders = {'referer': 'https://example.com/'};
    await room.setPlayer(reopen: true);
    final playlist = room.player.opened!;
    expect(playlist.index, 1);
    expect(playlist.medias.map((m) => m.uri), room.playerUrls);
    expect(playlist.medias.last.httpHeaders, room.playHeaders);
  });

  test('合并乱序、重叠窗口，截断过期缓存，不跨时间戳空洞', () {
    expect(
        timeShiftWindow([
          (start: 70, end: 100),
          (start: 30, end: 50),
          (start: 48, end: 80),
          (start: 12, end: 11),
          (start: double.nan, end: 120),
          (start: 0, end: double.infinity),
        ], 60),
        (start: 40.0, end: 100.0));
    expect(timeShiftWindow([(start: 0, end: 10), (start: 5, end: 100)], 120), (start: 0.0, end: 100.0));
    expect(timeShiftWindow([(start: 0, end: 100), (start: 120, end: 132)], 60), (start: 120.0, end: 132.0));
    expect(timeShiftWindow([], 60), isNull);
    expect(timeShiftWindow([(start: 0, end: 0.1)], 60), isNull);
  });

  test('拖动时冻结窗口，松手拒绝已淘汰的目标，跳转不跨流', () async {
    c.start(60);
    c.sample();
    c.beginDrag(42);
    data = (position: 106, ranges: [(start: 20, end: 106)]);
    c.sample();
    expect(c.window!.end, 100);
    await c.endDrag(42);
    expect(jumps, isEmpty);
    expect(events.single, contains('缓存'));
    expect(c.window!.start, 46);
    c.beginDrag(70);
    c.reset();
    await c.endDrag(70);
    expect(jumps, isEmpty);
    expect(c.window, isNull);
    expect(c.active, isFalse);
  });

  test('拖到缓存起点时，按播放器毫秒精度取整后仍在可跳转范围内', () async {
    data = (position: 30, ranges: [(start: 14.0007, end: 30)]);
    c.start(60);
    c.sample();
    c.beginDrag(14.0007);
    await c.endDrag(14.0007);
    expect(jumps.single, 14.001);
  });

  test('回看、前进和回到直播，跳转后复核是否追上', () async {
    c.start(60);
    c.sample();
    for (final value in [60.0, 80.0]) {
      c.beginDrag(value);
      await c.endDrag(value);
      expect(c.behind, isTrue);
    }
    expect(events, ['clear']);
    await c.goLive();
    expect(jumps, [60, 80, 99.9]);
    expect(c.behind, isTrue, reason: '跳转命令完成不代表播放器已追到直播');
    now = now.add(const Duration(seconds: 3));
    data = (position: 82, ranges: [(start: 20, end: 103)]);
    c.sample();
    expect(events.last, 'reopen');
  });

  test('暂停恢复触发自动回直播时取消未松手的拖动', () async {
    c.start(60);
    c.sample();
    c.playingChanged(false);
    c.beginDrag(65);
    now = now.add(const Duration(seconds: 61));
    data = null;
    c.playingChanged(true);
    expect(c.dragging, isFalse);
    expect(controls.draggingTimeShift, isFalse);
    await c.endDrag(65);
    expect(jumps, isEmpty);
    expect(events.last, 'reopen');
  });

  test('短暂停从原位置继续，超时暂停提示并重拉停滞的直播', () {
    c.start(60);
    c.sample();
    c.playingChanged(false);
    now = now.add(const Duration(seconds: 5));
    data = (position: 100, ranges: [(start: 10, end: 105)]);
    c.sample();
    c.playingChanged(true);
    expect(jumps, isEmpty);
    expect(c.behind, isTrue);
    c.playingChanged(false);
    now = now.add(const Duration(seconds: 61));
    c.playingChanged(true);
    expect(events, ['clear', contains('过期'), 'reopen']);
  });

  test('暂停期间缓存停止增长，恢复时即使读到积压包也重拉', () {
    c.start(60);
    c.sample();
    c.playingChanged(false);
    now = now.add(const Duration(seconds: 15));
    data = (position: 100, ranges: [(start: 90, end: 101)]);
    c.playingChanged(true);
    expect(jumps, isEmpty);
    expect(events.last, 'reopen');
  });

  test('流时间戳回退时丢弃旧拖动，缓存消失后仍能回到直播', () async {
    c.start(60);
    c.sample();
    c.beginDrag(64);
    data = (position: 80, ranges: [(start: 40, end: 80)]);
    await c.endDrag(64);
    expect(jumps, isEmpty);
    c.beginDrag(60);
    await c.endDrag(60);
    data = null;
    c.sample();
    expect(c.window, isNull);
    await c.goLive();
    expect(events.last, 'reopen');
  });

  test('跳转期间换流，旧结果不能污染新进度或弹幕', () async {
    c.start(60);
    c.sample();
    pending = Completer();
    c.beginDrag(65);
    final task = c.endDrag(65);
    expect(c.nativeSeeking, isTrue);
    c.start(60);
    pending!.complete();
    await task;
    expect(c.behind, isFalse);
    expect(events, isEmpty);
    expect(c.window, isNull);
  });

  Widget bar(PlayerHost host, double width) => MaterialApp(
          home: Scaffold(
        body: SizedBox(
            width: width,
            child: LiveTimeShiftBar(
              controller: c,
              host: host,
              child: const Text('底栏'),
            )),
      ));

  for (final host in [PlayerHost.windowed, PlayerHost.fullscreen]) {
    testWidgets('$host 触屏拖动、鼠标点击、自动隐藏与返回直播', (tester) async {
      c.start(60);
      controls.showControls();
      await tester.pumpWidget(bar(host, 480));
      await tester.pump(const Duration(milliseconds: 500));
      final slider = find.byType(Slider);
      expect(find.text('可回看'), findsOneWidget);
      expect(find.text('01:00'), findsOneWidget);
      expect(tester.getCenter(slider).dy, lessThan(tester.getCenter(find.text('底栏')).dy));
      final drag = await tester.startGesture(tester.getCenter(slider));
      await drag.moveBy(const Offset(-50, 0));
      await tester.pump(const Duration(seconds: 6));
      expect(controls.showControlsState.value, isTrue);
      expect(c.dragging, isTrue);
      expect(find.textContaining('−00:'), findsOneWidget);
      expect(find.text('直播'), findsOneWidget);
      expect(jumps, isEmpty);
      await drag.up();
      await tester.pump();
      expect(jumps.single, inInclusiveRange(40, 90));
      expect(find.text('落后'), findsOneWidget);
      expect(find.text('回到直播'), findsOneWidget);
      await tester.tap(slider, kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect(jumps.length, 2);
      await tester.tap(find.text('回到直播'));
      await tester.pump();
      expect(jumps.last, 99.9);
      now = now.add(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('直播'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      expect(controls.showControlsState.value, isFalse);
      c.reset();
      controls.hideControlsTimer?.cancel();
    });
  }

  testWidgets('拖动中切到小窗，放弃预览并恢复自动隐藏', (tester) async {
    c.start(60);
    controls.showControls();
    c.sample();
    await tester.pumpWidget(bar(PlayerHost.windowed, 480));
    final gesture = await tester.startGesture(tester.getCenter(find.byType(Slider)));
    await gesture.moveBy(const Offset(-40, 0));
    await tester.pump();
    expect(c.dragging, isTrue);
    await tester.pumpWidget(bar(PlayerHost.smallWindow, 300));
    await gesture.up();
    await tester.pump(const Duration(seconds: 6));
    expect(c.dragging, isFalse);
    expect(controls.showControlsState.value, isFalse);
    expect(jumps, isEmpty);
    c.reset();
  });

  testWidgets('320 宽度下保持轨道位置，预览不越界，松手后显示实际落后时间', (tester) async {
    c.start(60);
    c.sample();
    await tester.pumpWidget(bar(PlayerHost.windowed, 320));
    final slider = find.byType(Slider);
    final original = tester.getRect(slider);
    final bounds = tester.getRect(find.byType(LiveTimeShiftBar));
    SliderThemeData currentTheme() => SliderTheme.of(tester.element(slider));
    expect(currentTheme().trackHeight, 6);
    expect(currentTheme().thumbShape, isA<HandleThumbShape>());
    expect(currentTheme().trackShape, isA<GappedSliderTrackShape>());
    c.beginDrag(40);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(currentTheme().trackHeight, closeTo(8, 0.01));
    for (final target in [40.0, 80.0, 100.0]) {
      c.preview(target);
      await tester.pump();
      final bubble = tester.getRect(find.textContaining(RegExp(r'^−\d{2}:\d{2}$')));
      expect(bubble.bottom, lessThan(original.center.dy));
      expect(bubble.left, greaterThanOrEqualTo(bounds.left));
      expect(bubble.right, lessThanOrEqualTo(bounds.right));
      expect(tester.getRect(slider), original);
    }
    await c.endDrag(80);
    data = (position: 80, ranges: [(start: 40, end: 100)]);
    await tester.pump();
    expect(find.text('落后'), findsOneWidget);
    expect(find.text('00:20'), findsOneWidget);
    expect(find.text('回到直播'), findsOneWidget);
    expect(tester.getRect(slider), original);
    expect(find.textContaining(RegExp(r'^−\d{2}:\d{2}$')), findsNothing);
    c.beginDrag(55);
    await tester.pump();
    expect(find.text('00:20'), findsOneWidget);
    expect(find.text('−00:45'), findsOneWidget);
    c.cancelDrag();
    expect(jumps, [80]);
    await tester.pump();
    expect(tester.takeException(), isNull);
    controls.hideControlsTimer?.cancel();
    c.reset();
  });

  testWidgets('窄屏和未读到缓存时不溢出，小窗和多开不显示进度条', (tester) async {
    c.start(60);
    c.sample();
    for (final width in [104.0, 105.0, 167.0, 168.0]) {
      await tester.pumpWidget(bar(PlayerHost.windowed, width));
      expect(find.byType(Slider), findsOneWidget, reason: 'width=$width');
      expect(tester.takeException(), isNull, reason: 'width=$width');
    }
    for (final host in [PlayerHost.smallWindow, PlayerHost.tile]) {
      await tester.pumpWidget(bar(host, 168));
      expect(find.byType(Slider), findsNothing);
      expect(tester.takeException(), isNull);
    }
    data = null;
    c.sample();
    await tester.pumpWidget(bar(PlayerHost.windowed, 168));
    expect(find.byType(Slider), findsNothing);
    c.reset();
  });

  testWidgets('dense 模式压缩行高至 28dp，兼容回看按钮、气泡定位和大字号', (tester) async {
    for (final width in [320.0, 420.0]) {
      data = (position: 100.0, ranges: [(start: 40.0, end: 100.0)]);
      c.start(60);
      c.sample();
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: Scaffold(
              body: SizedBox(
                width: width,
                child: LiveTimeShiftBar(
                  key: ValueKey(width),
                  controller: c,
                  host: PlayerHost.windowed,
                  dense: true,
                  child: const SizedBox(height: 36, child: Text('底栏')),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'width=$width');
      final barRect = tester.getRect(find.byType(LiveTimeShiftBar));
      final slider = find.byType(Slider);
      final sliderRect = tester.getRect(slider);
      expect(barRect.height, 64, reason: 'width=$width 应为时移 28 + 底栏 36');
      expect(sliderRect.height, 28, reason: 'width=$width');
      SliderThemeData currentTheme() => SliderTheme.of(tester.element(slider));
      expect(currentTheme().trackHeight, 4, reason: 'width=$width 静止轨高');

      c.beginDrag(40);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(currentTheme().trackHeight, closeTo(6, 0.01), reason: 'width=$width 拖动轨高');
      for (final target in [40.0, 70.0, 100.0]) {
        c.preview(target);
        await tester.pump();
        final bubble = tester.getRect(find.textContaining(RegExp(r'^−\d{2}:\d{2}$')));
        expect(bubble.bottom, lessThan(sliderRect.center.dy), reason: 'width=$width target=$target');
        expect(bubble.left, greaterThanOrEqualTo(barRect.left), reason: 'width=$width target=$target');
        expect(bubble.right, lessThanOrEqualTo(barRect.right), reason: 'width=$width target=$target');
      }

      await c.endDrag(80);
      data = (position: 80.0, ranges: [(start: 40.0, end: 100.0)]);
      await tester.pump();
      expect(find.text('回到直播'), findsOneWidget);
      final goLiveRect = tester.getRect(find.byType(FilledButton));
      expect(goLiveRect.height, lessThanOrEqualTo(28), reason: 'width=$width 回到直播按钮不可撑高行高');
      expect(tester.getRect(find.byType(LiveTimeShiftBar)).height, 64, reason: 'width=$width 回看态总高');
      expect(tester.takeException(), isNull, reason: 'width=$width 回看态');
      controls.hideControlsTimer?.cancel();
      c.reset();
    }
  });
}
