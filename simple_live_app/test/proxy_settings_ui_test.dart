import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/modules/settings/proxy/proxy_settings_controller.dart';
import 'package:simple_live_app/modules/settings/proxy/proxy_settings_page.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/services/proxy/proxy_models.dart';
import 'package:simple_live_app/services/proxy/proxy_service.dart';
import 'package:simple_live_app/services/proxy/system_proxy_detector.dart';
import 'package:simple_live_app/services/secure_vault_service.dart';

import 'support/prism_test_app.dart';

class _FakeStorage extends LocalStorageService {
  final Map<dynamic, dynamic> store = {};

  @override
  T getValue<T>(dynamic key, T defaultValue) {
    final val = store[key];
    return val is T ? val : defaultValue;
  }

  @override
  T? getNullValue<T>(dynamic key, T? defaultValue) {
    final val = store[key];
    return val is T ? val : defaultValue;
  }

  @override
  Future setValue<T>(dynamic key, T value) async {
    store[key] = value;
  }

  @override
  Future removeValue<T>(dynamic key) async {
    store.remove(key);
  }
}

class _FakeAppSettingsController extends AppSettingsController {
  @override
  // ignore: must_call_super
  Future<void> onInit() async {}
}

class _FakeDetector extends SystemProxyDetector {
  const _FakeDetector(this.snapshot);

  final SystemProxySnapshot snapshot;

  @override
  Future<SystemProxySnapshot> detect() async => snapshot;
}

class _MemoryVaultStore implements VaultStore {
  final Map<String, String> data = {};

  @override
  Future<void> clear() async => data.clear();

  @override
  Future<void> delete(String key) async => data.remove(key);

  @override
  String? get(String key) => data[key];

  @override
  Future<void> put(String key, String value) async => data[key] = value;
}

void main() {
  setUp(() async {
    Get.reset();
    Get.testMode = true;
    final storage = _FakeStorage();
    Get.put<LocalStorageService>(storage);
    final vault = SecureVaultService()..initWithStore(_MemoryVaultStore());
    Get.put<SecureVaultService>(vault);
    final settings = Get.put<AppSettingsController>(_FakeAppSettingsController());
    settings.proxyMode.value = ProxyMode.system.storageValue;
    settings.proxyType.value = ProxyProtocol.http.storageValue;
    settings.proxyHost.value = '';
    settings.proxyPort.value = 7897;
    final proxyService = ProxyService(
      detector: const _FakeDetector(
        SystemProxySnapshot(
          endpoint: ProxyEndpoint(protocol: ProxyProtocol.http, host: '127.0.0.1', port: 7897),
          source: 'test',
        ),
      ),
      rustProxySetter: (url, bypass) {},
    );
    Get.put<ProxyService>(proxyService);
    await proxyService.apply();
    Get.put<ProxySettingsController>(ProxySettingsController());
  });

  tearDown(Get.reset);

  testWidgets('displays system proxy status, switches to custom and validates form without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      wrapPrismTestApp(
        const ProxySettingsPage(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('代理已生效'), findsOneWidget);
    expect(find.text('http://127.0.0.1:7897'), findsOneWidget);
    expect(find.text('重新检测'), findsOneWidget);
    expect(find.text('绕过规则'), findsNothing);
    expect(find.text('保存绕过规则'), findsNothing);

    // 切换为自定义代理
    final controller = Get.find<ProxySettingsController>();
    await controller.setMode(ProxyMode.custom.storageValue);
    await tester.pumpAndSettle();

    expect(find.text('自定义代理'), findsWidgets);
    expect(find.text('保存并应用'), findsOneWidget);
    expect(find.text('绕过规则'), findsNothing);
    expect(find.text('保存绕过规则'), findsNothing);

    // 非法输入校验
    controller.hostController.text = 'http://127.0.0.1:7897';
    controller.portController.text = '99999';
    expect(await controller.saveAndApplyCustom(), isFalse);
    await tester.pumpAndSettle();
    expect(controller.hostError.value, isNotNull);
    expect(controller.portError.value, isNotNull);

    // 合法输入保存并应用
    controller.hostController.text = '127.0.0.1';
    controller.portController.text = '7890';
    expect(await controller.saveAndApplyCustom(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('http://127.0.0.1:7890'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });
}
