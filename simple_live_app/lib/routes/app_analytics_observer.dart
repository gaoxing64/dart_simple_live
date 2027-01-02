import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';

class AppAnalyticsObserver extends NavigatorObserver {
  AppAnalyticsObserver({this.onScreen});

  static AppAnalyticsObserver get observer => AppAnalyticsObserver();

  final void Function(String name)? onScreen;

  static void logScreen(String name) {
    if (!AppSettingsController.instance.firebaseEnable.value) {
      return;
    }
    if (Firebase.apps.isEmpty) return;
    FirebaseAnalytics.instance.logScreenView(
      screenName: name,
      screenClass: name,
    );
  }

  void _log(Route<dynamic>? route) {
    if (route == null) return;

    if (!AppSettingsController.instance.firebaseEnable.value) {
      return;
    }

    final String? name = route.settings.name;
    if (name == null) return;

    if (onScreen case final callback?) {
      callback(name);
      return;
    }

    // Firebase 目前只为 Android 配置了运行参数。iOS 保留观察器，补齐
    // FirebaseOptions 后无需再改调用方即可发送页面事件。
    if (Firebase.apps.isEmpty) return;

    FirebaseAnalytics.instance.logScreenView(
      screenName: name,
      screenClass: name,
    );
  }

  @override
  void didPush(Route route, Route? previousRoute) {
    _log(route);
    super.didPush(route, previousRoute);
  }

  @override
  void didPop(Route route, Route? previousRoute) {
    _log(previousRoute);
    super.didPop(route, previousRoute);
  }

  @override
  void didReplace({Route? newRoute, Route? oldRoute}) {
    _log(newRoute);
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
  }
}
