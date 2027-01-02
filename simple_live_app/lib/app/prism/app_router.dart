import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/modules/category/detail/category_detail_controller.dart';
import 'package:simple_live_app/modules/category/detail/category_detail_page.dart';
import 'package:simple_live_app/modules/follow_user/follow_app_setting/follow_app_settings_controller.dart';
import 'package:simple_live_app/modules/follow_user/follow_app_setting/follow_app_settings_page.dart';
import 'package:simple_live_app/modules/follow_user/follow_info_setting/follow_info_controller.dart';
import 'package:simple_live_app/modules/follow_user/follow_info_setting/follow_info_page.dart';
import 'package:simple_live_app/modules/follow_user/follow_user_controller.dart';
import 'package:simple_live_app/modules/follow_user/follow_user_page.dart';
import 'package:simple_live_app/modules/indexed/indexed_controller.dart';
import 'package:simple_live_app/modules/indexed/indexed_page.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_app/modules/live_room/live_room_page.dart';
import 'package:simple_live_app/modules/live_room/multi_play/multi_play_session.dart';
import 'package:simple_live_app/modules/mine/account/account_controller.dart';
import 'package:simple_live_app/modules/mine/account/account_page.dart';
import 'package:simple_live_app/modules/mine/account/bilibili/web_login_controller.dart';
import 'package:simple_live_app/modules/mine/account/bilibili/web_login_page.dart';
import 'package:simple_live_app/modules/mine/account/douyin/douyin_qr_login_controller.dart';
import 'package:simple_live_app/modules/mine/account/douyin/douyin_qr_login_page.dart';
import 'package:simple_live_app/modules/mine/account/qr_login/qr_login_controller.dart';
import 'package:simple_live_app/modules/mine/account/qr_login/qr_login_page.dart';
import 'package:simple_live_app/modules/mine/history/history_controller.dart';
import 'package:simple_live_app/modules/mine/history/history_page.dart';
import 'package:simple_live_app/modules/mine/parse/parse_controller.dart';
import 'package:simple_live_app/modules/mine/parse/parse_page.dart';
import 'package:simple_live_app/modules/search/search_controller.dart';
import 'package:simple_live_app/modules/search/search_page.dart';
import 'package:simple_live_app/modules/settings/appstyle_settings/appstyle_setting_page.dart';
import 'package:simple_live_app/modules/settings/auto_exit_settings_page.dart';
import 'package:simple_live_app/modules/settings/danmu_settings_page.dart';
import 'package:simple_live_app/modules/settings/danmu_shield/danmu_shield_controller.dart';
import 'package:simple_live_app/modules/settings/danmu_shield/danmu_shield_page.dart';
import 'package:simple_live_app/modules/settings/indexed_settings/indexed_settings_controller.dart';
import 'package:simple_live_app/modules/settings/indexed_settings/indexed_settings_page.dart';
import 'package:simple_live_app/modules/settings/other/other_settings_controller.dart';
import 'package:simple_live_app/modules/settings/other/other_settings_page.dart';
import 'package:simple_live_app/modules/settings/play_settings_page.dart';
import 'package:simple_live_app/modules/settings/player_layout_settings_page.dart';
import 'package:simple_live_app/modules/settings/proxy/proxy_settings_controller.dart';
import 'package:simple_live_app/modules/settings/proxy/proxy_settings_page.dart';
import 'package:simple_live_app/modules/settings/shortcut_settings_page.dart';
import 'package:simple_live_app/modules/sync/local_sync/device/sync_device_controller.dart';
import 'package:simple_live_app/modules/sync/local_sync/device/sync_device_page.dart';
import 'package:simple_live_app/modules/sync/local_sync/local_sync_controller.dart';
import 'package:simple_live_app/modules/sync/local_sync/local_sync_page.dart';
import 'package:simple_live_app/modules/sync/local_sync/scan_qr/sync_scan_qr_controller.dart';
import 'package:simple_live_app/modules/sync/local_sync/scan_qr/sync_scan_qr_page.dart';
import 'package:simple_live_app/modules/sync/remote_sync/room/remote_sync_room_controller.dart';
import 'package:simple_live_app/modules/sync/remote_sync/room/remote_sync_room_page.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/remote_sync_webdav_config_page.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/remote_sync_webdav_controller.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/remote_sync_webdav_page.dart';
import 'package:simple_live_app/modules/sync/sync_page.dart';
import 'package:simple_live_app/routes/app_analytics_observer.dart';
import 'package:simple_live_app/routes/live_room_route_args.dart';
import 'package:simple_live_app/routes/route_path.dart';

/// 基于 `PrismApp` 原生 `Navigator` 的统一路由层（彻底取代 `GetMaterialApp`）。
///
/// 保留 GetX 的 DI / 响应式（`Get.put` / `Get.find` / `Obx` / `GetView`），
/// 由 [RouteControllerScope] 在路由生命周期内自动注册与回收页面级 Controller。
class AppRouter {
  AppRouter._();

  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>(debugLabel: 'PrismRootNavigator');

  /// 当前正在构建路由的参数暂存（供原有读取 `Get.arguments` 的控制器兼容读取）。
  static Object? _currentArguments;
  static Object? get currentArguments => _currentArguments;

  static BuildContext? get maybeContext => navigatorKey.currentContext;

  static BuildContext get context {
    final ctx = navigatorKey.currentContext;
    assert(ctx != null, 'AppRouter navigatorKey has no mounted context.');
    return ctx!;
  }

  static NavigatorState? get navigator => navigatorKey.currentState;

  static Widget buildHome() {
    return RouteControllerScope<IndexedController>(
      create: () => IndexedController(),
      child: const IndexedPage(),
    );
  }

  static Future<T?>? pushNamed<T>(
    String routeName, {
    Object? arguments,
  }) {
    final nav = navigator;
    if (nav == null) return null;
    if (Platform.isAndroid || Platform.isIOS) {
      AppAnalyticsObserver.logScreen(routeName);
    }
    return nav.pushNamed<T>(routeName, arguments: arguments);
  }

  static Future<T?>? offNamed<T, TO>(
    String routeName, {
    Object? arguments,
    TO? result,
  }) {
    final nav = navigator;
    if (nav == null) return null;
    if (Platform.isAndroid || Platform.isIOS) {
      AppAnalyticsObserver.logScreen(routeName);
    }
    return nav.pushReplacementNamed<T, TO>(
      routeName,
      arguments: arguments,
      result: result,
    );
  }

  static void pop<T>([T? result]) {
    navigator?.pop<T>(result);
  }

  static Future<bool> maybePop<T>([T? result]) async {
    final nav = navigator;
    if (nav == null) return false;
    return nav.maybePop<T>(result);
  }

  static Route<dynamic>? onGenerateRoute(RouteSettings settings) {
    final name = settings.name;
    final args = settings.arguments;
    final Widget? page = _buildPage(name, args);
    if (page == null) return null;
    // 全平台统一使用 prism_ui 原生 CardPageRoute（iOS 27 弹簧侧滑推入 + 前页视差退让 + 边缘返回）。
    return CardPageRoute<dynamic>(
      settings: settings,
      builder: (_) => page,
    );
  }

  static Widget? _buildPage(String? name, Object? arguments) {
    switch (name) {
      case RoutePath.kIndex:
        return buildHome();
      case RoutePath.kHistory:
        return RouteControllerScope<HistoryController>(
          create: () => HistoryController(),
          child: const HistoryPage(),
        );
      case RoutePath.kFollowUser:
        return RouteControllerScope<FollowUserController>(
          create: () => FollowUserController(),
          child: const FollowUserPage(),
        );
      case RoutePath.kSearch:
        return RouteControllerScope<AppSearchController>(
          arguments: arguments,
          create: () => AppSearchController(
            initialSiteId: arguments is String ? arguments : null,
          ),
          child: const SearchPage(),
        );
      case RoutePath.kCategoryDetail:
        final list = arguments as List;
        return RouteControllerScope<CategoryDetailController>(
          arguments: arguments,
          create: () => CategoryDetailController(
            site: list[0],
            subCategory: list[1],
          ),
          child: const CategoryDetailPage(),
        );
      case RoutePath.kLiveRoomDetail:
        final args = arguments as LiveRoomRouteArgs;
        return RouteControllerScope<LiveRoomSessionController>(
          arguments: arguments,
          create: () => LiveRoomSessionController(
            LiveRoomController(
              pSite: args.site,
              pRoomId: args.roomId,
              together: args.together,
            ),
          ),
          child: const LiveRoomRoute(),
        );
      case RoutePath.kSettingsDanmu:
        return const DanmuSettingsPage();
      case RoutePath.kAppstyleSetting:
        return const AppStyleSettingPage();
      case RoutePath.kSettingsPlay:
        return const PlaySettingsPage();
      case RoutePath.kSettingsShortcuts:
        return const ShortcutSettingsPage();
      case RoutePath.kSettingsPlayerLayout:
        return const PlayerLayoutSettingsPage();
      case RoutePath.kSettingsAutoExit:
        return const AutoExitSettingsPage();
      case RoutePath.kTools:
        return RouteControllerScope<ParseController>(
          create: () => ParseController(),
          child: const ParsePage(),
        );
      case RoutePath.kSettingsDanmuShield:
        return RouteControllerScope<DanmuShieldController>(
          create: () => DanmuShieldController(),
          child: const DanmuShieldPage(),
        );
      case RoutePath.kSettingsIndexed:
        return RouteControllerScope<IndexedSettingsController>(
          create: () => IndexedSettingsController(),
          child: const IndexedSettingsPage(),
        );
      case RoutePath.kSettingsAccount:
        return RouteControllerScope<AccountController>(
          create: () => AccountController(),
          child: const AccountPage(),
        );
      case RoutePath.kBiliBiliWebLogin:
        return RouteControllerScope<BiliBiliWebLoginController>(
          arguments: arguments,
          create: () => BiliBiliWebLoginController(),
          child: const BiliBiliWebLoginPage(),
        );
      case RoutePath.kAccountQRLogin:
        return RouteControllerScope<QRLoginController>(
          arguments: arguments,
          create: () => QRLoginController(),
          child: const QRLoginPage(),
        );
      case RoutePath.kDouyinQRLogin:
        return RouteControllerScope<DouyinQrLoginController>(
          arguments: arguments,
          create: () => DouyinQrLoginController(),
          child: const DouyinQrLoginPage(),
        );
      case RoutePath.kSync:
        return const SyncPage();
      case RoutePath.kLocalSync:
        return RouteControllerScope<LocalSyncController>(
          arguments: arguments,
          create: () => LocalSyncController((arguments as String?) ?? ''),
          child: const LocalSyncPage(),
        );
      case RoutePath.kSyncScan:
        return RouteControllerScope<SyncScanQRControlelr>(
          create: () => SyncScanQRControlelr(),
          child: const SyncScanQRPage(),
        );
      case RoutePath.kLocalSyncDevice:
        final map = arguments as Map;
        return RouteControllerScope<SyncDeviceController>(
          arguments: arguments,
          create: () => SyncDeviceController(
            client: map['client'],
            info: map['info'],
          ),
          child: const SyncDevicePage(),
        );
      case RoutePath.kRemoteSyncRoom:
        return RouteControllerScope<RemoteSyncRoomController>(
          arguments: arguments,
          create: () => RemoteSyncRoomController((arguments as String?) ?? ''),
          child: const RemoteSyncRoomPage(),
        );
      case RoutePath.kRemoteSyncWebDav:
        return RouteControllerScope<RemoteSyncWebDAVController>(
          create: () => RemoteSyncWebDAVController(),
          child: const RemoteSyncWebDAVPage(),
        );
      case RoutePath.kRemoteSyncWebDavConfig:
        return const RemoteSyncWebDAVConfigPage();
      case RoutePath.kSettingsOther:
        return RouteControllerScope<OtherSettingsController>(
          create: () => OtherSettingsController(),
          child: const OtherSettingsPage(),
        );
      case RoutePath.kSettingsProxy:
        return RouteControllerScope<ProxySettingsController>(
          create: () => ProxySettingsController(),
          child: const ProxySettingsPage(),
        );
      case RoutePath.kSettingsFollow:
        return RouteControllerScope<FollowAppSettingsController>(
          create: () => FollowAppSettingsController(),
          child: const FollowSettingsPage(),
        );
      case RoutePath.kFollowInfo:
        return RouteControllerScope<FollowInfoController>(
          arguments: arguments,
          create: () => FollowInfoController(),
          child: const FollowInfoPage(),
        );
      default:
        return null;
    }
  }
}

/// 路由参数作用域：让不依赖 `GetMaterialApp` 的控制器也能通过 `RouteArgumentsScope` 获取参数。
class RouteArgumentsScope extends InheritedWidget {
  const RouteArgumentsScope({
    super.key,
    required this.arguments,
    required super.child,
  });

  final Object? arguments;

  static Object? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RouteArgumentsScope>()?.arguments;

  @override
  bool updateShouldNotify(RouteArgumentsScope oldWidget) => arguments != oldWidget.arguments;
}

/// 自动绑定并回收页面级 GetX Controller 的路由作用域。
class RouteControllerScope<T extends GetxController> extends StatefulWidget {
  const RouteControllerScope({
    super.key,
    required this.create,
    required this.child,
    this.arguments,
    this.tag,
  });

  final T Function() create;
  final Widget child;
  final Object? arguments;
  final String? tag;

  @override
  State<RouteControllerScope<T>> createState() => _RouteControllerScopeState<T>();
}

class _RouteControllerScopeState<T extends GetxController> extends State<RouteControllerScope<T>> {
  late final bool _owned;

  @override
  void initState() {
    super.initState();
    final prevArgs = AppRouter._currentArguments;
    AppRouter._currentArguments = widget.arguments;
    try {
      if (Get.isRegistered<T>(tag: widget.tag)) {
        _owned = false;
      } else {
        Get.put<T>(widget.create(), tag: widget.tag);
        _owned = true;
      }
    } finally {
      AppRouter._currentArguments = prevArgs;
    }
  }

  @override
  void dispose() {
    if (_owned && Get.isRegistered<T>(tag: widget.tag)) {
      Get.delete<T>(tag: widget.tag);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RouteArgumentsScope(
      arguments: widget.arguments,
      child: widget.child,
    );
  }
}
