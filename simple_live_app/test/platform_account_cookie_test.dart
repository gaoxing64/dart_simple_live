import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/models/db/account.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/live_room_prefetch.dart';
import 'package:simple_live_app/services/platform_service.dart';

class _FakeDBService extends DBService {
  final Map<String, Account> accounts = {};

  @override
  Future addAccount(Account account) async {
    accounts[account.id] = account;
  }

  @override
  List<Account> getAllAccounts() => accounts.values.toList();
}

class _FakeLiveSite extends LiveSite {
  _FakeLiveSite(String siteId) {
    id = siteId;
    name = siteId;
  }

  final List<String> attrsHistory = [];
  AccountInfo nextAccountInfo = AccountInfo();

  @override
  void setSiteAttrs(String data) {
    attrsHistory.add(data);
  }

  @override
  Future<AccountInfo> getAccountInfo({required String credential}) async {
    return nextAccountInfo;
  }
}

LiveRoomDetail _detail(String roomId) => LiveRoomDetail(
      roomId: roomId,
      title: 'title-$roomId',
      cover: '',
      userName: 'user-$roomId',
      userAvatar: '',
      online: 1,
      status: true,
      url: 'https://example.com/$roomId',
    );

void _seedPrefetch(String siteId, String roomId) {
  LiveRoomPrefetch.putDetail(siteId, roomId, _detail(roomId));
  LiveRoomPrefetch.putQualities(
    siteId,
    roomId,
    [LivePlayQuality(quality: '原画', data: '0', sort: 0)],
  );
  LiveRoomPrefetch.putPlayUrl(
    siteId,
    roomId,
    '原画',
    LivePlayUrl(urls: ['https://example.com/$siteId/$roomId.flv']),
  );
}

void main() {
  late _FakeDBService fakeDb;
  late Site origDouyu;
  late Site origDouyin;
  late _FakeLiveSite fakeDouyu;
  late _FakeLiveSite fakeDouyin;

  setUp(() {
    Get.testMode = true;
    fakeDb = _FakeDBService();
    Get.put<DBService>(fakeDb);

    origDouyu = Sites.allSites[Constant.kDouyu]!;
    origDouyin = Sites.allSites[Constant.kDouyin]!;
    fakeDouyu = _FakeLiveSite(Constant.kDouyu);
    fakeDouyin = _FakeLiveSite(Constant.kDouyin);

    Sites.allSites[Constant.kDouyu] = Site(
      id: origDouyu.id,
      name: origDouyu.name,
      logo: origDouyu.logo,
      iconData: origDouyu.iconData,
      liveSite: fakeDouyu,
    );
    Sites.allSites[Constant.kDouyin] = Site(
      id: origDouyin.id,
      name: origDouyin.name,
      logo: origDouyin.logo,
      iconData: origDouyin.iconData,
      liveSite: fakeDouyin,
    );
  });

  tearDown(() {
    Sites.allSites[Constant.kDouyu] = origDouyu;
    Sites.allSites[Constant.kDouyin] = origDouyin;
    LiveRoomPrefetch.invalidateSite(Constant.kDouyu);
    LiveRoomPrefetch.invalidateSite(Constant.kDouyin);
    LiveRoomPrefetch.invalidateSite('${Constant.kDouyu}_alt');
    Get.reset();
  });

  test('invalidateSite 仅清理目标平台缓存且不误伤同前缀站点', () {
    _seedPrefetch(Constant.kDouyu, '100');
    _seedPrefetch('${Constant.kDouyu}_alt', '100');
    _seedPrefetch(Constant.kDouyin, '200');

    LiveRoomPrefetch.invalidateSite(Constant.kDouyu);

    expect(LiveRoomPrefetch.takeDetail(Constant.kDouyu, '100'), isNull);
    expect(LiveRoomPrefetch.takeQualities(Constant.kDouyu, '100'), isNull);
    expect(LiveRoomPrefetch.takePlayUrl(Constant.kDouyu, '100', '原画'), isNull);

    expect(LiveRoomPrefetch.takeDetail('${Constant.kDouyu}_alt', '100'), isNotNull);
    expect(LiveRoomPrefetch.takeQualities('${Constant.kDouyu}_alt', '100'), isNotNull);
    expect(LiveRoomPrefetch.takePlayUrl('${Constant.kDouyu}_alt', '100', '原画'), isNotNull);
    expect(LiveRoomPrefetch.takeDetail(Constant.kDouyin, '200'), isNotNull);
  });

  test('斗鱼退出登录时显式下发清空 attrs 并失效预取缓存', () async {
    _seedPrefetch(Constant.kDouyu, '100');
    _seedPrefetch(Constant.kDouyin, '200');
    final service = PlatformService();
    final account = Account(
      id: '1',
      siteId: Constant.kDouyu,
      userName: 'tester',
      credential: jsonEncode({'cookie': 'acf_uid=1', 'dy_did': 'custom', 'LTP0': 'old'}),
      isActive: true,
      createdAt: 1,
      updatedAt: 2,
    );
    service.accountList.assignAll([account]);

    await service.accountLogout(account);

    final stored = fakeDb.accounts['1']!;
    expect(stored.credential, '');
    expect(stored.isActive, isFalse);
    expect(stored.userName, '');
    expect(fakeDouyu.attrsHistory, hasLength(1));
    expect(
      jsonDecode(fakeDouyu.attrsHistory.single),
      {
        'cookie': '',
        'dy_did': PlatformService.defaultDouyuDyDid,
        'LTP0': '',
      },
    );
    expect(LiveRoomPrefetch.takeDetail(Constant.kDouyu, '100'), isNull);
    expect(LiveRoomPrefetch.takeQualities(Constant.kDouyu, '100'), isNull);
    expect(LiveRoomPrefetch.takePlayUrl(Constant.kDouyu, '100', '原画'), isNull);
    expect(LiveRoomPrefetch.takeDetail(Constant.kDouyin, '200'), isNotNull);
  });

  test('抖音退出登录时显式下发空 cookie JSON 并失效预取缓存', () async {
    _seedPrefetch(Constant.kDouyin, '200');
    _seedPrefetch(Constant.kDouyu, '100');
    final service = PlatformService();
    final account = Account(
      id: '2',
      siteId: Constant.kDouyin,
      userName: 'tester',
      credential: jsonEncode({'cookie': 'ttwid=abc'}),
      isActive: true,
      createdAt: 1,
      updatedAt: 2,
    );
    service.accountList.assignAll([account]);

    await service.accountLogout(account);

    expect(fakeDouyin.attrsHistory, hasLength(1));
    expect(jsonDecode(fakeDouyin.attrsHistory.single), {'cookie': ''});
    expect(LiveRoomPrefetch.takeDetail(Constant.kDouyin, '200'), isNull);
    expect(LiveRoomPrefetch.takeDetail(Constant.kDouyu, '100'), isNotNull);
  });

  test('登录成功后下发新凭证并失效该平台预取缓存', () async {
    _seedPrefetch(Constant.kDouyu, '100');
    _seedPrefetch(Constant.kDouyin, '200');
    final service = PlatformService();
    final refreshed = jsonEncode({'cookie': 'acf_uid=2', 'dy_did': 'did2', 'LTP0': 'ltp2'});
    fakeDouyu.nextAccountInfo = AccountInfo(
      name: 'tester2',
      credential: refreshed,
      isValid: true,
    );
    final account = Account(
      id: '1',
      siteId: Constant.kDouyu,
      credential: jsonEncode({'cookie': 'acf_uid=1'}),
      isActive: false,
      createdAt: 1,
      updatedAt: 2,
    );
    service.accountList.assignAll([account]);

    final ok = await service.accountLogin(account);

    expect(ok, isTrue);
    expect(fakeDb.accounts['1']!.credential, refreshed);
    expect(fakeDouyu.attrsHistory, [refreshed]);
    expect(LiveRoomPrefetch.takeDetail(Constant.kDouyu, '100'), isNull);
    expect(LiveRoomPrefetch.takeQualities(Constant.kDouyu, '100'), isNull);
    expect(LiveRoomPrefetch.takePlayUrl(Constant.kDouyu, '100', '原画'), isNull);
    expect(LiveRoomPrefetch.takeDetail(Constant.kDouyin, '200'), isNotNull);
  });

  test('getAccountInfo 回传空 credential 时保留原凭证并失效预取缓存', () async {
    _seedPrefetch(Constant.kDouyu, '100');
    final service = PlatformService();
    final originalCred = jsonEncode({'cookie': 'acf_uid=1'});
    fakeDouyu.nextAccountInfo = AccountInfo(
      name: 'tester',
      credential: '',
      isValid: true,
    );
    final account = Account(
      id: '1',
      siteId: Constant.kDouyu,
      credential: originalCred,
      isActive: false,
      createdAt: 1,
      updatedAt: 2,
    );
    service.accountList.assignAll([account]);

    final ok = await service.accountLogin(account);

    expect(ok, isTrue);
    expect(fakeDb.accounts['1']!.credential, originalCred);
    expect(fakeDouyu.attrsHistory, [originalCred]);
    expect(LiveRoomPrefetch.takeDetail(Constant.kDouyu, '100'), isNull);
  });
}
