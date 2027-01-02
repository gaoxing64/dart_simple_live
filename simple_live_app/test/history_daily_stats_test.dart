import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:simple_live_app/models/db/history.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/resources/history_sync_resource.dart';

History _history() => History(
      id: 'huya_123',
      roomId: '123',
      siteId: 'huya',
      userName: '主播',
      face: '',
      updateTime: DateTime(2026, 10, 24, 12),
    );

void main() {
  test('旧 JSON 缺每日字段时回落空表', () {
    final history = History.fromJson({
      'id': 'huya_123',
      'roomId': '123',
      'siteId': 'huya',
      'userName': '主播',
      'face': '',
      'updateTime': DateTime(2026, 10, 24, 12).toString(),
    });

    expect(history.dailyWatchSeconds, isEmpty);
    expect(history.dailySyncSeconds, isEmpty);
    expect(history.dailyWatchSessions, isEmpty);
  });

  test('JSON 往返保留每日观看、未同步增量与观看时段', () {
    final history = _history()
      ..dailyWatchSeconds = {
        '2026-10-24': 120,
      }
      ..dailySyncSeconds = {
        '2026-10-24': 30,
      }
      ..dailyWatchSessions = {
        '2026-10-24': [36000, 36120],
      };

    final restored = History.fromJson(history.toJson());
    expect(restored.dailyWatchSeconds, history.dailyWatchSeconds);
    expect(restored.dailySyncSeconds, history.dailySyncSeconds);
    expect(restored.dailyWatchSessions, history.dailyWatchSessions);
  });

  test('copyWith 保留每日字段与观看时段', () {
    final history = _history()
      ..dailyWatchSeconds = {'2026-10-24': 60}
      ..dailySyncSeconds = {'2026-10-24': 15}
      ..dailyWatchSessions = {
        '2026-10-24': [72000, 72060],
      };

    final copied = history.copyWith(userName: '新主播名');
    expect(copied.dailyWatchSeconds, {'2026-10-24': 60});
    expect(copied.dailySyncSeconds, {'2026-10-24': 15});
    expect(copied.dailyWatchSessions, {
      '2026-10-24': [72000, 72060],
    });
  });

  test('Hive HistoryAdapter 二进制读写往返支持 dailyWatchSessions', () async {
    final tempDir = await Directory.systemTemp.createTemp('history_adapter_test_');
    try {
      Hive.init(tempDir.path);
      if (!Hive.isAdapterRegistered(2)) {
        Hive.registerAdapter(HistoryAdapter());
      }
      final box = await Hive.openBox<History>('history_test_box');
      final original = _history()
        ..dailyWatchSeconds = {'2027-01-02': 900}
        ..dailyWatchSessions = {
          '2027-01-02': [72000, 72900],
        };
      await box.put(original.id, original);
      await box.close();

      final reopened = await Hive.openBox<History>('history_test_box');
      final loaded = reopened.get(original.id);
      expect(loaded, isNotNull);
      expect(loaded!.dailyWatchSeconds, {'2027-01-02': 900});
      expect(loaded.dailyWatchSessions, {
        '2027-01-02': [72000, 72900],
      });
      await reopened.close();
    } finally {
      await Hive.close();
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    }
  });

  test('HistorySyncResource.merge 对 dailyWatchSessions 做幂等区间并集', () {
    final resource = HistorySyncResource();
    final local = [
      _history()
        ..watchDuration = '01:00:00'
        ..syncDuration = 0
        ..dailyWatchSeconds = {'2027-01-02': 1800}
        ..dailyWatchSessions = {
          '2027-01-02': [36000, 37800],
        },
    ];
    final remote = [
      _history()
        ..watchDuration = '01:00:00'
        ..syncDuration = 0
        ..updateTime = DateTime(2027, 1, 2, 23)
        ..dailyWatchSeconds = {'2027-01-02': 3600}
        ..dailyWatchSessions = {
          '2027-01-02': [72000, 73800],
        },
    ];

    final merged = resource.merge(local, remote);
    expect(merged.single.dailyWatchSessions, {
      '2027-01-02': [36000, 37800, 72000, 73800],
    });
  });
}
