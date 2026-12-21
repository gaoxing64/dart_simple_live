import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/routes/app_analytics_observer.dart';
import 'package:simple_live_app/routes/app_pages.dart';

class _AnalyticsSettingsController extends AppSettingsController {
  _AnalyticsSettingsController() {
    firebaseEnable.value = true;
  }

  @override
  // ignore: must_call_super
  Future<void> onInit() async {}
}

PageRoute<void> _route(String? name) {
  return PageRouteBuilder<void>(
    settings: RouteSettings(name: name),
    pageBuilder: (_, __, ___) => const SizedBox.shrink(),
  );
}

void main() {
  setUp(() {
    Get.testMode = true;
    Get.reset();
    Get.put<AppSettingsController>(_AnalyticsSettingsController());
  });

  tearDown(Get.reset);

  test('命名页面路由会发送页面名称', () {
    final screens = <String>[];
    final observer = AppAnalyticsObserver(onScreen: screens.add);

    observer.didPush(_route('/search'), null);

    expect(screens, ['/search']);
  });

  test('匿名页面路由不会发送页面事件', () {
    final screens = <String>[];
    final observer = AppAnalyticsObserver(onScreen: screens.add);

    observer.didPush(_route(null), null);

    expect(screens, isEmpty);
  });

  test('应用内页面路由都有非空名称', () {
    for (final page in AppPages.routes) {
      expect(page.name, isNotEmpty, reason: '${page.page} 缺少路由名称');
    }
  });
}
