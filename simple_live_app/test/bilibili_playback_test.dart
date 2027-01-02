import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:flutter/widgets.dart';
import 'support/prism_test_app.dart';
import 'package:media_kit/media_kit.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_controls.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/services/screen_awake_service.dart';
import 'package:simple_live_app/services/stream_relay/stream_relay_service.dart';

class _PlayerState implements PlayerState {
  @override
  bool buffering = false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PlayerStream implements PlayerStream {
  final bufferingController = StreamController<bool>.broadcast();

  @override
  Stream<bool> get buffering => bufferingController.stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Player implements Player {
  final opened = <Media>[];
  final _state = _PlayerState();
  final _stream = _PlayerStream();

  set buffering(bool value) {
    _state.buffering = value;
    _stream.bufferingController.add(value);
  }

  @override
  PlayerState get state => _state;

  @override
  PlayerStream get stream => _stream;

  @override
  PlatformPlayer? get platform => null;

  @override
  Future<void> open(Playable playable, {bool play = true}) async {
    opened.add(playable as Media);
  }

  Future<void> closeFake() => _stream.bufferingController.close();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TestStorage extends LocalStorageService {
  @override
  T getValue<T>(dynamic key, T defaultValue) => defaultValue;

  @override
  Future<void> setValue<T>(dynamic key, T value) async {}
}

class _DelayedSource extends LiveSite {
  final response = Completer<LivePlayUrl>();

  @override
  Future<LivePlayUrl> getPlayUrls({required LiveRoomDetail detail, required LivePlayQuality quality}) =>
      response.future;
}

class _Room extends LiveRoomController {
  _Room({Site? source}) : super(pSite: source ?? Sites.allSites[Constant.kBiliBili]!, pRoomId: '6');

  @override
  bool get useAndroidBilibiliPlayer => true;

  final _fakePlayer = _Player();

  @override
  _Player get player => _fakePlayer;
}

void main() {
  const first = 'https://a.bilivideo.com/live.flv?quality=1';
  const second = 'https://b.bilivideo.com/live.m3u8';
  late _Room room;

  setUp(() {
    Get.testMode = true;
    Get.put(StreamRelayService());
    Get.put(ScreenAwakeService(toggle: (_) async {}));
    room = _Room()
      ..currentLineIndex = 0
      ..playerUrls = [first, second]
      ..playHeaders = {'referer': 'https://live.bilibili.com'};
    room.playUrls.assignAll(room.playerUrls);
  });

  tearDown(() async {
    room.timeShift.dispose();
    await room.player.closeFake();
    Get.reset();
  });

  testWidgets('两条直链同秒打开失败也能结束加载，旧线路事件不会跳过新线路', (tester) async {
    ScreenAwakeService.instance.acquire(room);
    room.player.buffering = true;
    await tester.pumpWidget(wrapPrismTestApp(buildPlaybackOverlay(room)));
    expect(find.byType(PlayerLoadingOverlay), findsOneWidget);

    await room.setPlayer();
    room.mediaError('Failed to open $first.');
    room.mediaError('Failed to open $first.');
    expect(room.currentLineIndex, 1);
    expect(room.errorMsg.value, isEmpty);
    expect(room.player.opened.map((m) => m.uri), [first, second]);
    expect(room.player.opened.last.httpHeaders, room.playHeaders);
    expect(ScreenAwakeService.instance.enabled, isTrue);

    room.timeShift.start(60);
    room.mediaError('Failed to open $second.');
    expect(room.timeShift.active, isFalse);
    room.mediaEnd();
    expect(ScreenAwakeService.instance.enabled, isFalse);
    expect(room.player.opened, hasLength(2));

    // mpv 打开失败后 buffering 仍可能为 true，此时终态错误文案必须优先于加载层。
    await tester.pump();
    expect(room.player.state.buffering, isTrue);
    expect(find.text('播放失败，请刷新重试'), findsOneWidget);
    expect(find.byType(PlayerLoadingOverlay), findsNothing);
  });

  test('换线前发起的画质请求晚到，不得覆盖新线路或重置时移', () async {
    Get.put<LocalStorageService>(_TestStorage());
    final source = _DelayedSource();
    final site = Site(id: 'delayed', name: '测试', logo: '', iconData: AppIcons.liveTv, liveSite: source);
    final other = _Room(source: site)
      ..detail.value = LiveRoomDetail(
        roomId: '6',
        title: '测试',
        cover: '',
        userName: '测试',
        userAvatar: '',
        online: 1,
        status: true,
        url: first,
      )
      ..playerUrls = [first, second]
      ..currentQuality = 0;
    addTearDown(() async {
      other.timeShift.dispose();
      await other.player.closeFake();
    });
    other.qualities.add(LivePlayQuality(quality: '原画', data: 'original'));
    other.playUrls.assignAll(other.playerUrls);
    final oldRequest = other.getPlayUrl();
    other.changePlayLine(1);
    other.timeShift.start(60);
    source.response.complete(LivePlayUrl(urls: [first]));
    await oldRequest;
    expect(other.player.opened.single.uri, second);
    expect(other.currentLineIndex, 1);
    expect(other.timeShift.active, isTrue);
  });

  test('带空白或引号的打开失败消息也能命中当前直链并换线', () async {
    await room.setPlayer();
    room.mediaError("  Failed to open '$first'.  ");
    expect(room.currentLineIndex, 1);
    expect(room.player.opened.map((m) => m.uri), [first, second]);
  });

  test('尚无在途直链时忽略迟到的打开失败事件', () {
    room.mediaError('Failed to open $first.');
    expect(room.currentLineIndex, 0);
    expect(room.player.opened, isEmpty);
    expect(room.errorMsg.value, isEmpty);
  });

  test('手动重新选择线路后允许再次恢复', () async {
    await room.setPlayer();
    room.mediaError('Failed to open $first.');
    room.mediaError('Failed to open $second.');
    room.changePlayLine(0);
    expect(room.errorMsg.value, isEmpty);
    room.mediaError('Failed to open $first.');
    expect(room.player.opened.map((m) => m.uri), [first, second, first, second]);
  });

  test('离开房间后不因迟到的错误或 EOS 再次打开播放器', () async {
    await room.setPlayer();
    await room.releaseMediaControls();
    room.mediaError('Failed to open $first.');
    room.mediaEnd();
    expect(room.player.opened, hasLength(1));
    expect(room.currentLineIndex, 0);
  });

  test('Android B 站属性表覆盖开启、读取信任根失败回退与离开恢复', () {
    expect(
      buildAndroidBilibiliProperties(enabled: false, previouslyConfigured: false),
      isEmpty,
    );
    expect(
      buildAndroidBilibiliProperties(
        enabled: true,
        previouslyConfigured: false,
        caFile: '/data/user/0/com.golive.app/cache/cacerts.pem',
      ),
      {
        'tls-ca-file': '/data/user/0/com.golive.app/cache/cacerts.pem',
        'tls-verify': 'yes',
        'ytdl': 'no',
      },
    );
    expect(
      buildAndroidBilibiliProperties(
        enabled: true,
        previouslyConfigured: false,
        caFile: null,
      ),
      {
        'tls-ca-file': '',
        'tls-verify': 'yes',
        'ytdl': 'no',
      },
    );
    expect(
      buildAndroidBilibiliProperties(
        enabled: false,
        previouslyConfigured: true,
      ),
      {
        'tls-ca-file': '',
        'tls-verify': 'yes',
        'ytdl': 'yes',
      },
    );
  });
}
