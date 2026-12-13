import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/models/db/history.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/history_service.dart';

class _FakeDBService extends DBService {
  final histories = <String, History>{};
  final follows = <String, FollowUser>{};

  @override
  History? getHistory(String id) => histories[id];

  @override
  Future<void> addOrUpdateHistory(History history) async {
    histories[history.id] = history;
  }

  @override
  bool getFollowExist(String id) {
    final follow = follows[id];
    return follow != null && !follow.deleted;
  }

  @override
  List<History> getHistories() => histories.values.toList()..sort((a, b) => b.updateTime.compareTo(a.updateTime));
}

const _roomId = 'huya_123';

History _history() => History(
      id: _roomId,
      roomId: '123',
      siteId: 'huya',
      userName: '测试主播',
      face: '',
      updateTime: DateTime(2026, 1, 1),
    );

FollowUser _follow() => FollowUser(
      id: _roomId,
      roomId: '123',
      siteId: 'huya',
      userName: '测试主播',
      face: '',
      addTime: DateTime(2026, 1, 1),
    );

void main() {
  late _FakeDBService db;
  late HistoryService service;

  setUp(() {
    Get.testMode = true;
    Get.reset();
    db = _FakeDBService();
    Get.put<DBService>(db);
    service = Get.put(HistoryService());
  });

  tearDown(() {
    service.stop();
    Get.reset();
  });

  test('未关注房间保留观看记录但不累计时长', () async {
    service.start(_history());
    final stored = db.getHistory(_roomId)!;
    final visitTime = stored.updateTime;
    expect(service.getHistories().map((history) => history.id), contains(_roomId));

    await Future<void>.delayed(const Duration(milliseconds: 30));
    service.stop(roomId: _roomId);

    expect(stored.updateTime, visitTime);
    expect(stored.watchDuration, '00:00:00');
    expect(stored.dailyWatchSeconds, isEmpty);
  });

  test('已关注房间正常累计时长', () async {
    db.follows[_roomId] = _follow();
    service.start(_history());
    final stored = db.getHistory(_roomId)!;

    await Future<void>.delayed(const Duration(milliseconds: 1100));
    service.stop(roomId: _roomId);

    expect(stored.duration.inSeconds, greaterThanOrEqualTo(1));
    expect(
      stored.dailyWatchSeconds.values.fold<int>(0, (total, seconds) => total + seconds),
      greaterThanOrEqualTo(1),
    );
  });

  test('未关注房间 reset 不启动计时', () async {
    final history = _history();
    db.histories[_roomId] = history;
    final before = history.updateTime;

    service.reset(_roomId);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    service.stop(roomId: _roomId);

    expect(history.updateTime, before);
  });

  test('播放中取消关注后不再落盘时长', () async {
    final follow = _follow();
    db.follows[_roomId] = follow;
    service.start(_history());
    final stored = db.getHistory(_roomId)!;
    final before = stored.updateTime;

    follow.deleted = true;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    service.stop(roomId: _roomId);

    expect(stored.updateTime, before);
    expect(stored.watchDuration, '00:00:00');
    expect(stored.dailyWatchSeconds, isEmpty);
  });
}
