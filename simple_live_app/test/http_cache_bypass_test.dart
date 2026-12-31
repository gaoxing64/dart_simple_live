import 'package:flutter_test/flutter_test.dart';
import 'package:livecore/livecore.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/modules/live_room/player/playback_http_headers.dart';
import 'package:simple_live_app/services/live_room_prefetch.dart';

LiveRoomDetail _detail(String roomId) => LiveRoomDetail(
      roomId: roomId,
      title: 'title-$roomId',
      cover: '',
      userName: 'user-$roomId',
      userAvatar: '',
      online: 1,
      status: true,
      url: 'https://live.douyin.com/$roomId',
    );

void main() {
  test('LiveRoomPrefetch.invalidate 仅清除目标房间的全部缓存', () {
    final targetQualities = [LivePlayQuality(quality: '原画', data: '[]', sort: 1)];
    LiveRoomPrefetch.putDetail(Constant.kDouyin, '100', _detail('100'));
    LiveRoomPrefetch.putQualities(Constant.kDouyin, '100', targetQualities);
    LiveRoomPrefetch.putPlayUrl(
      Constant.kDouyin,
      '100',
      '原画',
      LivePlayUrl(urls: ['http://example.com/100.flv']),
    );
    LiveRoomPrefetch.putPlayUrl(
      Constant.kDouyin,
      '100',
      '蓝光',
      LivePlayUrl(urls: ['http://example.com/100-hd.flv']),
    );

    // 同平台另一房间与另一平台同号房间不受影响
    LiveRoomPrefetch.putDetail(Constant.kDouyin, '200', _detail('200'));
    LiveRoomPrefetch.putDetail(Constant.kBiliBili, '100', _detail('100'));

    LiveRoomPrefetch.invalidate(Constant.kDouyin, '100');

    expect(LiveRoomPrefetch.takeDetail(Constant.kDouyin, '100'), isNull);
    expect(LiveRoomPrefetch.takeQualities(Constant.kDouyin, '100'), isNull);
    expect(LiveRoomPrefetch.takePlayUrl(Constant.kDouyin, '100', '原画'), isNull);
    expect(LiveRoomPrefetch.takePlayUrl(Constant.kDouyin, '100', '蓝光'), isNull);

    expect(LiveRoomPrefetch.takeDetail(Constant.kDouyin, '200'), isNotNull);
    expect(LiveRoomPrefetch.takeDetail(Constant.kBiliBili, '100'), isNotNull);

    LiveRoomPrefetch.invalidate(Constant.kDouyin, '200');
    LiveRoomPrefetch.invalidate(Constant.kBiliBili, '100');
  });

  test('buildPlaybackHttpHeaders 仅为抖音附加禁缓存头且不修改原 map', () {
    final original = <String, String>{'Referer': 'https://live.douyin.com/'};
    final douyin = buildPlaybackHttpHeaders(siteId: Constant.kDouyin, baseHeaders: original);
    expect(douyin, isNotNull);
    expect(douyin!['Referer'], 'https://live.douyin.com/');
    expect(douyin['Cache-Control'], 'no-cache');
    expect(douyin['Pragma'], 'no-cache');
    expect(original.containsKey('Cache-Control'), isFalse);

    final douyinFromNull = buildPlaybackHttpHeaders(siteId: Constant.kDouyin);
    expect(douyinFromNull, {
      'Cache-Control': 'no-cache',
      'Pragma': 'no-cache',
    });

    final bili = buildPlaybackHttpHeaders(siteId: Constant.kBiliBili, baseHeaders: original);
    expect(bili, same(original));
    expect(buildPlaybackHttpHeaders(siteId: Constant.kDouyu), isNull);
  });
}
