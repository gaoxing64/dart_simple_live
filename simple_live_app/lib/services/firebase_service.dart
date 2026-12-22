// only for Android
import 'dart:ui';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';

class FirebaseService extends GetxService {
  static FirebaseService get instance => Get.find<FirebaseService>();

  @override
  void onInit() {
    bool e = AppSettingsController.instance.firebaseEnable.value;
    setCrashlytics(e);
    super.onInit();
  }

  static Future<void> setCrashlytics(bool enable) async {
    await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(enable);
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(enable);

    if (enable) {
      FlutterError.onError = (FlutterErrorDetails details) {
        final sanitizedMessage = LogSanitizer.redactText(details.exceptionAsString());
        final sanitizedDetails = details.copyWith(
          exception: sanitizedMessage,
          informationCollector: details.informationCollector == null
              ? null
              : () => details.informationCollector!().map(
                    (node) => DiagnosticsProperty<String>(
                      node.name,
                      LogSanitizer.redactText(node.toDescription()),
                    ),
                  ),
        );
        FirebaseCrashlytics.instance.recordFlutterFatalError(sanitizedDetails);
      };
      PlatformDispatcher.instance.onError = (error, stack) {
        FirebaseCrashlytics.instance.recordError(
          LogSanitizer.sanitizeError(error),
          stack,
          fatal: true,
        );
        return true;
      };
    } else {
      FlutterError.onError = FlutterError.dumpErrorToConsole;
      PlatformDispatcher.instance.onError = null;
    }
  }
}
