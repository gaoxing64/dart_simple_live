import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/services/changelog_service.dart';
import 'package:simple_live_app/services/local_storage_service.dart';

class _MemoryLocalStorage extends LocalStorageService {
  final values = <dynamic, dynamic>{};

  @override
  T getValue<T>(dynamic key, T defaultValue) {
    return values[key] as T? ?? defaultValue;
  }

  @override
  T? getNullValue<T>(dynamic key, T? defaultValue) {
    return values.containsKey(key) ? values[key] as T? : defaultValue;
  }

  @override
  Future<void> setValue<T>(dynamic key, T value) async {
    values[key] = value;
  }
}

class _ChangelogSettings extends AppSettingsController {
  _ChangelogSettings({required this.isFirstRun}) {
    firstRun = isFirstRun;
    firebaseEnable.value = false;
  }

  final bool isFirstRun;

  @override
  // ignore: must_call_super
  Future<void> onInit() async {}
}

void _setPackageVersion(String version) {
  Utils.packageInfo = PackageInfo(
    appName: 'Golive',
    packageName: 'com.golive.app',
    version: version,
    buildNumber: '1',
  );
}

void _installServices({
  required bool firstRun,
  Map<dynamic, dynamic> storage = const {},
}) {
  Get.reset();
  Get.testMode = true;
  final memory = _MemoryLocalStorage()..values.addAll(storage);
  Get.put<LocalStorageService>(memory);
  Get.put<AppSettingsController>(
    _ChangelogSettings(isFirstRun: firstRun),
  );
}

void main() {
  tearDown(Get.reset);

  group('unseenChanges', () {
    test('相同版本没有更新内容', () {
      expect(
        unseenChanges(lastSeen: '2.0.2', current: '2.0.2'),
        isEmpty,
      );
    });

    test('只返回上一个版本之后的内容', () {
      expect(
        unseenChanges(lastSeen: '2.0.1', current: '2.0.2'),
        kChangelog['2.0.2'],
      );
    });

    test('跨版本时按版本升序拼接更新内容', () {
      final changes = unseenChanges(
        lastSeen: '1.0.0',
        current: '2.0.0',
        changelog: {
          '2.0.0': const ['new'],
          '1.1.0': const ['middle'],
          '2.1.0': const ['future'],
          '1.0.1': const ['old'],
        },
      );

      expect(changes, ['old', 'middle', 'new']);
    });
  });

  group('ChangelogService', () {
    test('首次安装不展示更新说明并记录当前版本', () async {
      _setPackageVersion('2.0.2');
      _installServices(firstRun: true);
      final service = Get.put(ChangelogService());

      await service.init();

      expect(service.unseen.value, isNull);
      expect(
        LocalStorageService.instance.getValue(
          LocalStorageService.kLastSeenVersion,
          '',
        ),
        '2.0.2',
      );
    });

    test('已有安装缺少版本记录时展示当前版本内容', () async {
      _setPackageVersion('2.0.2');
      _installServices(firstRun: false);
      final service = Get.put(ChangelogService());

      await service.init();

      expect(service.unseen.value, kChangelog['2.0.2']);
      expect(
        LocalStorageService.instance.getNullValue<String>(
          LocalStorageService.kLastSeenVersion,
          null,
        ),
        isNull,
      );
    });

    testWidgets('用户确认后才把当前版本记录为已查看', (tester) async {
      _setPackageVersion('2.0.2');
      _installServices(
        firstRun: false,
        storage: {LocalStorageService.kLastSeenVersion: '2.0.1'},
      );
      final service = Get.put(ChangelogService());
      await service.init();

      await tester.pumpWidget(
        GetMaterialApp(
          home: const Scaffold(body: SizedBox.shrink()),
        ),
      );
      final showing = service.showIfNeeded();
      await tester.pumpAndSettle();

      expect(find.text('本次更新内容'), findsOneWidget);
      expect(
        LocalStorageService.instance.getNullValue<String>(
          LocalStorageService.kLastSeenVersion,
          null,
        ),
        '2.0.1',
      );

      await tester.tap(find.text('知道了'));
      await tester.pumpAndSettle();
      await showing;

      expect(
        LocalStorageService.instance.getNullValue<String>(
          LocalStorageService.kLastSeenVersion,
          null,
        ),
        '2.0.2',
      );
      expect(service.unseen.value, isNull);
    });
  });
}
