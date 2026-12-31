import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/chat_translator.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/live_room_page.dart';
import 'package:simple_live_app/modules/settings/play_settings_page.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/services/settings_export_policy.dart';
import 'package:simple_live_app/services/translation/chat_translation_models.dart';
import 'package:simple_live_app/services/translation/chat_translation_service.dart';
import 'package:simple_live_app/services/translation/index_translate_client.dart';
import 'package:simple_live_app/widgets/settings/settings_switch.dart';

class _FakeSettings extends AppSettingsController {
  @override
  // ignore: must_call_super
  Future<void> onInit() async {}

  @override
  void setChatTranslateEnabled(bool e) => chatTranslateEnabled.value = e;

  @override
  void setChatTranslateScope(int e) => chatTranslateScope.value = ChatTranslateScope.fromStorage(e).storageValue;

  @override
  void setChatTranslateTargetLang(String code) =>
      chatTranslateTargetLang.value = ChatTranslationLanguage.normalize(code);

  @override
  void setChatTranslateDisplayMode(int mode) =>
      chatTranslateDisplayMode.value = ChatTranslateDisplayMode.fromStorage(mode).storageValue;

  @override
  void setChatTranslateModel(String model) => chatTranslateModel.value = IndexTranslateModel.normalize(model);
}

class _StubClient extends IndexTranslateClient {
  _StubClient(this.handler);

  final Future<ChatTranslationResult> Function(String text) handler;

  @override
  Future<ChatTranslationResult> translate({
    required String text,
    required String targetLang,
    required String model,
    CancelToken? cancelToken,
  }) =>
      handler(text);
}

class _FakeRoom extends LiveRoomController {
  _FakeRoom({Site? site})
      : super(
          pSite: site ?? Sites.allSites[Constant.kTwitch]!,
          pRoomId: 'chat-translation-test',
        );

  int manualCalls = 0;

  @override
  LiveRoomController get focused => this;

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  void onClose() {}

  @override
  Future<void> translateChatMessage(LiveMessage msg) async {
    manualCalls++;
  }
}

LiveMessage _msg(String text) => LiveMessage(
      type: LiveMessageType.chat,
      userName: 'Alice',
      message: text,
      color: LiveMessageColor.white,
    );

void main() {
  setUp(() {
    Get.testMode = true;
    Get.put<AppSettingsController>(_FakeSettings());
  });

  tearDown(Get.reset);

  test('Sites marks Twitch as overseas and domestic sites as false', () {
    expect(Sites.allSites[Constant.kTwitch]!.isOverseas, isTrue);
    expect(Sites.allSites[Constant.kBiliBili]!.isOverseas, isFalse);
    expect(Sites.allSites[Constant.kDouyu]!.isOverseas, isFalse);
    expect(Sites.allSites[Constant.kHuya]!.isOverseas, isFalse);
    expect(Sites.allSites[Constant.kDouyin]!.isOverseas, isFalse);
  });

  test('SettingsExportPolicy allows all chat translation keys', () {
    final keys = {
      LocalStorageService.kChatTranslateEnabled: true,
      LocalStorageService.kChatTranslateScope: 0,
      LocalStorageService.kChatTranslateTargetLang: 'zh',
      LocalStorageService.kChatTranslateDisplayMode: 1,
      LocalStorageService.kChatTranslateModel: 'Index-Translate-9B',
    };
    expect(SettingsExportPolicy.filterForExport(keys), keys);
    expect(SettingsExportPolicy.filterForImport(keys), keys);
  });

  test('RoomChatTranslator honors overseas scope, per-room override, backfill, and reset', () async {
    final settings = Get.find<AppSettingsController>();
    final service = ChatTranslationService(
      client: _StubClient((text) async => ChatTranslationResult(ok: true, translatedText: '译:$text')),
    );
    addTearDown(service.onClose);

    var currentSite = Sites.allSites[Constant.kTwitch]!;
    final alive = <LiveMessage>[];
    final translator = RoomChatTranslator(
      siteProvider: () => currentSite,
      isFocusedProvider: () => true,
      isMessageAlive: alive.contains,
      onTranslationExpanded: () {},
      service: service,
      settingsProvider: () => settings,
    );

    expect(translator.isAutoTranslateActive, isFalse);

    settings.setChatTranslateEnabled(true);
    settings.setChatTranslateScope(ChatTranslateScope.overseasOnly.storageValue);
    expect(translator.isAutoTranslateActive, isTrue);

    currentSite = Sites.allSites[Constant.kBiliBili]!;
    expect(translator.isAutoTranslateActive, isFalse);

    settings.setChatTranslateScope(ChatTranslateScope.allSites.storageValue);
    expect(translator.isAutoTranslateActive, isTrue);

    // Per-room toggle overrides global state and backfills recent messages when turned on.
    settings.setChatTranslateEnabled(false);
    final recent = _msg('Good morning everyone');
    alive.add(recent);
    expect(translator.toggleAutoTranslate(recentMessages: [recent]), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(translator.peekEntry(recent)?.translatedText, '译:Good morning everyone');

    translator.reset();
    expect(translator.roomOverride.value, isNull);
    expect(translator.peekEntry(recent), isNull);
  });

  testWidgets('bubble renders bilingual, translation-only, manual loading, and retryable error', (tester) async {
    final room = Get.put<LiveRoomController>(_FakeRoom());
    final message = _msg('Hello chat');
    final settings = Get.find<AppSettingsController>();

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(body: const LiveRoomPage().buildMessageItem(message, context)),
        ),
      ),
    );
    expect(find.textContaining('Hello chat'), findsOneWidget);

    // Bilingual
    room.chatTranslator.entryOf(message).value = const ChatTranslationEntry(
      status: ChatTranslationStatus.translated,
      targetLang: 'zh',
      model: 'Index-Translate-2B',
      translatedText: '你好聊天室',
    );
    await tester.pump();
    expect(find.textContaining('Hello chat'), findsOneWidget);
    expect(find.text('你好聊天室'), findsOneWidget);

    // Translation-only
    settings.setChatTranslateDisplayMode(ChatTranslateDisplayMode.translationOnly.storageValue);
    await tester.pump();
    expect(find.textContaining('你好聊天室'), findsOneWidget);
    expect(find.textContaining('Hello chat'), findsNothing);

    // Manual loading
    room.chatTranslator.entryOf(message).value = const ChatTranslationEntry(
      status: ChatTranslationStatus.translating,
      targetLang: 'zh',
      model: 'Index-Translate-2B',
      manual: true,
    );
    await tester.pump();
    expect(find.text('翻译中…'), findsOneWidget);

    // Manual failed + retry tap
    room.chatTranslator.entryOf(message).value = const ChatTranslationEntry(
      status: ChatTranslationStatus.failed,
      targetLang: 'zh',
      model: 'Index-Translate-2B',
      errorMessage: '网络错误',
      manual: true,
    );
    await tester.pump();
    expect(find.text('翻译失败，点此重试'), findsOneWidget);
    await tester.tap(find.text('翻译失败，点此重试'));
    await tester.pump();
    expect((room as _FakeRoom).manualCalls, 1);
  });

  testWidgets('PlaySettingsPage and LiveRoomPage.buildSettings expose translation controls', (tester) async {
    tester.view.physicalSize = const Size(900, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final settings = Get.find<AppSettingsController>();
    await tester.pumpWidget(const MaterialApp(home: PlaySettingsPage()));
    await tester.pumpAndSettle();

    expect(find.text('聊天区翻译'), findsOneWidget);
    expect(find.text('聊天区自动翻译'), findsOneWidget);
    expect(find.text('自动翻译平台'), findsNothing);

    await tester.tap(find.text('聊天区自动翻译'));
    await tester.pump();
    expect(settings.chatTranslateEnabled.value, isTrue);
    expect(find.text('自动翻译平台'), findsOneWidget);

    Get.put<LiveRoomController>(_FakeRoom());
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(builder: (context) => Scaffold(body: const LiveRoomPage().buildSettings(context))),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('当前房间自动翻译'), findsOneWidget);
    final roomSwitch = tester.widget<SettingsSwitch>(
      find.ancestor(of: find.text('当前房间自动翻译'), matching: find.byType(SettingsSwitch)),
    );
    expect(roomSwitch.value, isTrue);
  });

  testWidgets('chat message area removes floating translate button and extra bottom padding', (tester) async {
    final room = Get.put<LiveRoomController>(_FakeRoom());
    room.messages.add(_msg('Hello'));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              Builder(builder: const LiveRoomPage().buildMessageArea),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Remix.translate_2), findsNothing);
    expect(find.text('最新'), findsNothing);
    final listView = tester.widget<ListView>(find.byType(ListView));
    expect(listView.padding, AppStyle.edgeInsetsA12);

    room.disableAutoScroll.value = true;
    await tester.pump();
    expect(find.text('最新'), findsOneWidget);
    expect(find.byIcon(Remix.translate_2), findsNothing);
  });

  testWidgets('buildSettings shows cooldown subtitle when auto translation is backed off', (tester) async {
    tester.view.physicalSize = const Size(900, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final settings = Get.find<AppSettingsController>();
    settings.setChatTranslateEnabled(true);
    final service = Get.put(
        ChatTranslationService(client: _StubClient((t) async => ChatTranslationResult(ok: true, translatedText: t))));
    service.autoBackoffActive.value = true;
    Get.put<LiveRoomController>(_FakeRoom());

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(builder: (context) => Scaffold(body: const LiveRoomPage().buildSettings(context))),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('聊天翻译限流冷却中，稍后自动恢复'), findsOneWidget);
  });
}
