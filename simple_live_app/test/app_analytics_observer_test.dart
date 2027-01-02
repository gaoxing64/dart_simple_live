import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/routes/app_analytics_observer.dart';
import 'package:simple_live_app/routes/route_path.dart';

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

  test('AppRouter 可以生成主要命名路由', () {
    for (final name in [
      RoutePath.kIndex,
      RoutePath.kHistory,
      RoutePath.kFollowUser,
      RoutePath.kSettingsDanmu,
      RoutePath.kAppstyleSetting,
      RoutePath.kSettingsPlay,
      RoutePath.kSync,
    ]) {
      final route = AppRouter.onGenerateRoute(RouteSettings(name: name));
      expect(route, isNotNull, reason: '缺少路由 $name');
    }
  });
}
