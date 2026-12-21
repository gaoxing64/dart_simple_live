import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/services/cdn/cdn_host_pool.dart';
import 'package:simple_live_app/services/cdn/cdn_pool_service.dart';
import 'package:simple_live_app/services/cdn/douyin_builtin_cdn_hosts.dart';
import 'package:simple_live_app/services/cdn_health_cache.dart';

void main() {
  tearDown(() {
    CdnPoolService.instance.resetForTest();
  });

  test('内置抖音清单非空、去重且全部合法', () {
    const classifier = DouyinCdnHostClassifier();
    expect(kDouyinBuiltinCdnHosts, isNotEmpty);
    expect(kDouyinBuiltinCdnHosts.toSet().length, kDouyinBuiltinCdnHosts.length);
    for (final host in kDouyinBuiltinCdnHosts) {
      expect(classifier.accepts(host), isTrue, reason: host);
    }
  });

  test('节点组归并与 CdnHealthCache 保持一致', () {
    const classifier = DouyinCdnHostClassifier();
    for (final host in const [
      'pull-flv-f11.douyinliving.com',
      'pull-hls-f11.douyinliving.com',
      'pull-lls-f11.douyinliving.com',
      'pull-x3-t5.douyincdn.com',
      'pull-x3-t5-hls.douyincdn.com',
      'pull-x3-t5-lls.douyincdn.com',
    ]) {
      expect(classifier.familyOf(host), CdnHealthCache.cdnFamilyOf(host), reason: host);
    }
    expect(
      classifier.familyOf('pull-flv-f11.douyinliving.com'),
      classifier.familyOf('pull-hls-f11.douyinliving.com'),
    );
    expect(
      classifier.familyOf('pull-x3-t5.douyincdn.com'),
      classifier.familyOf('pull-x3-t5-hls.douyincdn.com'),
    );
  });

  test('被动学习：去重、忽略非法域名/签名/lls、重启后可恢复', () {
    var now = DateTime(2026, 12, 22, 1, 0);
    final store = MemoryCdnPoolStore();
    final pool = CdnHostPool(
      platformId: 'douyin',
      classifier: const DouyinCdnHostClassifier(),
      store: store,
      builtinHosts: const ['pull-flv-f1.douyinliving.com'],
      clock: () => now,
    );

    final added = pool.observe([
      'http://pull-flv-new99.douyincdn.com/media/stream-12345.flv?expire=999&sign=secret',
      'http://pull-flv-new99.douyincdn.com/media/stream-12345.flv?expire=888&sign=other',
      'http://pull-hls-new99.douyincdn.com/media/stream-12345.m3u8?sign=secret',
      'http://pull-flv-f1-admin.douyinliving.com/admin.flv',
      'http://pull-lls-new99.douyincdn.com/live.sdp',
      'https://p3.douyinpic.com/avatar.jpeg',
    ]);

    expect(added, [
      'pull-flv-new99.douyincdn.com',
      'pull-hls-new99.douyincdn.com',
    ]);
    expect(pool.learnedRecords, hasLength(2));
    // 不保存房间号、签名直链或请求头
    expect(store.value, isNot(contains('secret')));
    expect(store.value, isNot(contains('stream-12345')));
    expect(store.value, isNot(contains('expire')));
    expect(store.value, isNot(contains('pull-flv-f1.douyinliving.com')));

    final decoded = json.decode(store.value) as Map<String, dynamic>;
    expect(decoded['platform'], 'douyin');
    final hosts = decoded['hosts'] as Map<String, dynamic>;
    expect(hosts.keys, containsAll(['pull-flv-new99.douyincdn.com', 'pull-hls-new99.douyincdn.com']));

    // 重复出现不增加记录，且在 touchInterval 内不重复落盘
    final writesBefore = store.writes;
    now = now.add(const Duration(minutes: 5));
    expect(
      pool.observe(['http://pull-flv-new99.douyincdn.com/media/stream-999.flv?sign=abc']),
      isEmpty,
    );
    expect(store.writes, writesBefore);

    // 模拟重启：新实例仍能读出动态记录
    final reloaded = CdnHostPool(
      platformId: 'douyin',
      classifier: const DouyinCdnHostClassifier(),
      store: store,
      builtinHosts: const ['pull-flv-f1.douyinliving.com'],
      clock: () => now,
    );
    expect(reloaded.containsHost('pull-flv-new99.douyincdn.com'), isTrue);
    expect(reloaded.containsHost('pull-flv-f1.douyinliving.com'), isTrue);
    expect(reloaded.learnedRecords, hasLength(2));
  });

  test('动态记录到期淘汰，内置清单不淘汰', () {
    var now = DateTime(2026, 12, 1);
    final store = MemoryCdnPoolStore();
    final pool = CdnHostPool(
      platformId: 'douyin',
      classifier: const DouyinCdnHostClassifier(),
      store: store,
      builtinHosts: const ['pull-flv-f1.douyinliving.com'],
      clock: () => now,
      retention: const Duration(days: 30),
    );

    pool.observe(['http://pull-flv-old1.douyincdn.com/a.flv']);
    expect(pool.learnedRecords, hasLength(1));

    now = now.add(const Duration(days: 31));
    pool.observe(['http://pull-flv-fresh2.douyincdn.com/b.flv']);
    expect(pool.containsHost('pull-flv-old1.douyincdn.com'), isFalse);
    expect(pool.containsHost('pull-flv-fresh2.douyincdn.com'), isTrue);
    expect(pool.containsHost('pull-flv-f1.douyinliving.com'), isTrue);
  });

  test('其它平台不使用抖音规则或池', () {
    final store = MemoryCdnPoolStore();
    CdnPoolService.instance.configureForTest(store: store);

    expect(CdnPoolService.instance.poolFor('bilibili'), isNull);
    expect(CdnPoolService.instance.poolFor('huya'), isNull);
    expect(CdnPoolService.instance.poolFor('douyu'), isNull);
    expect(
      CdnPoolService.instance.observe('bilibili', [
        'http://pull-flv-z1.douyincdn.com/a.flv',
      ]),
      isEmpty,
    );
    expect(store.writes, 0);

    // 抖音仍然正常被动学习
    expect(
      CdnPoolService.instance.observe('douyin', [
        'http://pull-flv-brandnew1.douyincdn.com/a.flv',
      ]),
      ['pull-flv-brandnew1.douyincdn.com'],
    );
    expect(store.writes, 1);
  });
}
