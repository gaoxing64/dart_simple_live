import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:flutter/widgets.dart';
import 'support/prism_test_app.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/utils/deep_link.dart';
import 'package:simple_live_app/app/utils/url_parse.dart';
import 'package:simple_live_app/modules/settings/indexed_settings/indexed_settings_controller.dart';
import 'package:simple_live_app/modules/settings/indexed_settings/indexed_settings_page.dart';
import 'package:simple_live_app/services/local_storage_service.dart';

import 'support/test_app_settings.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('slive_twitch_integration');
    Hive.init(tempDir.path);
  });

  setUp(() async {
    Get.testMode = true;
    await Get.put(LocalStorageService()).init();
    registerTestSettings(tempDir);
  });

  tearDown(() {
    Get.reset();
  });

  group('Sites.supportSites', () {
    test('默认 siteSort 下包含 Twitch 且位于末尾', () {
      final ids = Sites.supportSites.map((s) => s.id).toList();
      expect(ids, [
        Constant.kBiliBili,
        Constant.kDouyu,
        Constant.kHuya,
        Constant.kDouyin,
        Constant.kTwitch,
      ]);
    });
  });

  group('buildNativeAppLink (Twitch)', () {
    test('生成小写编码后的客户端与网页回退深链', () {
      final link = buildNativeAppLink(Constant.kTwitch, 'Shroud', const {});
      expect(link, isNotNull);
      expect(link!.nativeUrl, 'twitch://stream/shroud');
      expect(link.webUrl, 'https://www.twitch.tv/shroud');
    });

    test('roomId 为空或 null 时返回 null', () {
      expect(buildNativeAppLink(Constant.kTwitch, null, const {}), isNull);
      expect(buildNativeAppLink(Constant.kTwitch, '', const {}), isNull);
    });
  });

  group('UrlParse (Twitch)', () {
    test('解析常规、移动域名、参数、fragment 与大写频道名', () async {
      final cases = <String, String>{
        'https://www.twitch.tv/shroud': 'shroud',
        'https://m.twitch.tv/Faker': 'faker',
        'https://twitch.tv/XQC?referrer=raid': 'xqc',
        'https://www.twitch.tv/Caedrel#chat': 'caedrel',
        'https://www.twitch.tv/Feinberg/videos': 'feinberg',
      };

      for (final entry in cases.entries) {
        final result = await UrlParse.instance.parse(entry.key);
        expect(result.length, 2, reason: entry.key);
        expect(result[0], entry.value, reason: entry.key);
        expect((result[1] as Site).id, Constant.kTwitch, reason: entry.key);
      }
    });

    test('过滤非频道保留路径与空频道路径', () async {
      final rejected = [
        'https://www.twitch.tv/',
        'https://www.twitch.tv/directory',
        'https://www.twitch.tv/Directory/category/just-chatting',
        'https://www.twitch.tv/videos/123456',
        'https://www.twitch.tv/clips/abc',
        'https://www.twitch.tv/search?term=minecraft',
        'https://www.twitch.tv/settings/profile',
        'https://www.twitch.tv/downloads',
      ];

      for (final url in rejected) {
        final result = await UrlParse.instance.parse(url);
        expect(result, isEmpty, reason: url);
      }
    });
  });

  testWidgets('IndexedSettingsPage 平台排序列表展示 Twitch 且与 siteSort 长度一致', (
    tester,
  ) async {
    final settings = AppSettingsController.instance;
    final indexed = Get.put(IndexedSettingsController());

    await tester.pumpWidget(wrapPrismTestApp(const IndexedSettingsPage()));
    await tester.pumpAndSettle();

    final twitchTile = find.byKey(const ValueKey(Constant.kTwitch));
    await tester.scrollUntilVisible(
      twitchTile,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(twitchTile, findsOneWidget);
    expect(find.text('Twitch'), findsOneWidget);

    final siteSortList = tester.widget<ReorderableList>(
      find.ancestor(of: twitchTile, matching: find.byType(ReorderableList)),
    );
    expect(siteSortList.itemCount, indexed.siteSort.length);
    expect(indexed.siteSort.length, settings.siteSort.length);
  });
}
