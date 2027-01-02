import 'dart:io';
import 'dart:math' as math;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/prism/app_dialogs.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/app/utils/permission_handler.dart';
import 'package:simple_live_app/models/layout/live_room_panel_layout.dart';
import 'package:simple_live_app/requests/common_request.dart';
import 'package:url_launcher/url_launcher_string.dart';

typedef TextValidate = bool Function(String text);

class Utils {
  static late PackageInfo packageInfo;
  static DateFormat dateFormat = DateFormat('MM-dd HH:mm');
  static DateFormat dateFormatWithYear = DateFormat('yyyy-MM-dd HH:mm');
  static DateFormat timeFormat = DateFormat('HH:mm:ss');

  static String parseTime(DateTime? dt) {
    return dt.formattedContextualDateTime();
  }

  static Future<bool> showAlertDialog(
    String content, {
    String title = '',
    String confirm = '',
    String cancel = '',
    bool selectable = false,
    List<Widget>? actions,
  }) {
    return AppDialogs.showAlert(
      content,
      title: title,
      confirm: confirm,
      cancel: cancel,
      selectable: selectable,
      actions: actions,
    );
  }

  static Future<bool> showMessageDialog(
    String content, {
    String title = '',
    String confirm = '',
    bool selectable = false,
  }) {
    return AppDialogs.showMessage(
      content,
      title: title,
      confirm: confirm,
      selectable: selectable,
    );
  }

  static bool isRightDialogOpen(String title) => AppOverlay.isRightPanelOpen(title);

  static void showRightDialog({
    required String title,
    Widget? titleTrailing,
    Function()? onDismiss,
    required Widget child,
    double width = kDefaultLiveRoomRightPanelWidth,
    bool useSystem = false,
    double? matchWidth,
    double maxViewportFraction = kRightPanelMaxViewportFraction,
  }) {
    AppOverlay.showRightPanel(
      title: title,
      titleTrailing: titleTrailing,
      onDismiss: onDismiss,
      child: child,
      width: width,
      matchWidth: matchWidth,
      maxViewportFraction: maxViewportFraction,
    );
  }

  static Future<void> hideRightDialogAsync() => AppOverlay.hideRightPanelAsync();

  static void hideRightDialog() => AppOverlay.hideRightPanel();

  static const double kCompactBottomSheetHeight = 520;
  static const double kCompactBottomSheetMaxHeightRatio = 0.88;
  static const double kDefaultBottomSheetMaxHeightRatio = 9 / 16;
  static const double kCompactBottomSheetTileHeight = 44;

  static bool isCompactBottomSheetOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_BottomSheetCompactScope>();
    if (scope != null) {
      return scope.compact;
    }
    return MediaQuery.sizeOf(context).height < kCompactBottomSheetHeight;
  }

  static Future showBottomSheet({
    required String title,
    Widget? titleTrailing,
    required Widget child,
    double maxWidth = 600,
    double? maxHeight,
  }) {
    return AppDialogs.showAdaptiveSheet(
      title: title,
      titleTrailing: titleTrailing,
      child: child,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
    );
  }

  static Future<String?> showEditTextDialog(
    String content, {
    String title = '',
    String? hintText,
    String confirm = '',
    String cancel = '',
    TextValidate? validate,
  }) {
    return AppDialogs.showEditText(
      content,
      title: title,
      hintText: hintText,
      confirm: confirm,
      cancel: cancel,
      validate: validate,
    );
  }

  static Future<Map<String, String>?> showEditTextsDialog(
    List<TextEditItem> items, {
    String title = '',
    String confirm = '',
    String cancel = '',
  }) {
    return AppDialogs.showEditTexts(
      items
          .map(
            (e) => PrismTextEditItem(
              key: e.key,
              label: e.label ?? '',
              value: e.value,
              hintText: e.hintText,
              obscureText: e.obscureText,
              allowToggleObscure: e.allowToggleObscure,
              keyboardType: e.keyboardType,
              enableSuggestions: e.enableSuggestions,
              enableIMEPersonalizedLearning: e.enableIMEPersonalizedLearning,
              validate: e.validate,
            ),
          )
          .toList(),
      title: title,
      confirm: confirm,
      cancel: cancel,
    );
  }

  static Future<T?> showOptionDialog<T>(
    List<T> contents,
    T value, {
    String title = '',
  }) {
    return AppDialogs.showOption<T>(
      contents,
      value,
      title: title,
    );
  }

  static Future<T?> showInformationHelpDialog<T>({
    required List<Widget> content,
    Widget? title,
    List<Widget>? actions,
  }) {
    return AppDialogs.showHelp<T>(
      content: content,
      title: title is Text ? (title.data ?? '帮助') : '帮助',
      actions: actions,
    );
  }

  /// 全局返回：优先关闭浮层/右侧面板，否则对根路由执行 maybePop。
  static void appBack() {
    if (AppOverlay.dismissTopOverlay()) {
      return;
    }
    AppRouter.maybePop();
  }

  static Future showStatement() async {
    final text = await rootBundle.loadString('assets/statement.txt');
    final result = await showAlertDialog(
      text,
      selectable: true,
      title: '免责声明',
      confirm: '已阅读并同意',
      cancel: '退出',
    );
    if (!result) {
      exit(0);
    }
  }

  static Future<T?> showMapOptionDialog<T>(
    Map<T, String> contents,
    T value, {
    String title = '',
  }) {
    return AppDialogs.showMapOption<T>(
      {
        for (final entry in contents.entries) entry.key: entry.value.tr,
      },
      value,
      title: title,
    );
  }

  static void checkUpdate({bool showMsg = false}) async {
    try {
      final currentVer = Utils.parseVersion(packageInfo.version);
      final request = CommonRequest();
      final versionInfo = await request.checkUpdate();
      if (versionInfo.versionNum > currentVer) {
        await showFloatingDialog<void>(
          context: AppRouter.context,
          child: Builder(
            builder: (dialogContext) => AlertDialog(
              title: '发现新版本 ${versionInfo.version}',
              child: Text(versionInfo.versionDesc),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('取消'),
                ),
                TextButton(
                  onPressed: () {
                    launchUrlString(
                      versionInfo.downloadUrl,
                      mode: LaunchMode.externalApplication,
                    );
                  },
                  child: const Text('更新'),
                ),
              ],
            ),
          ),
        );
      } else {
        if (showMsg) {
          AppOverlay.showToast('当前已经是最新版本了');
        }
      }
    } catch (e) {
      Log.logPrint(e);
      if (showMsg) {
        AppOverlay.showToast('检查更新失败', level: BannerLevel.error);
      }
    }
  }

  static int parseVersion(String version) {
    final sp = version.split('.');
    var num = '';
    for (final item in sp) {
      num = num + item.padLeft(2, '0');
    }
    return int.parse(num);
  }

  static String onlineToString(int num) {
    return num.humanizedCompact(locale: 'zh_CN');
  }

  static Future<bool> checkPhotoPermission() async {
    try {
      if (!Platform.isIOS) {
        return true;
      }
      var status = await Permission.photos.status;
      if (status == PermissionStatus.granted) {
        return true;
      }
      status = await Permission.photos.request();
      if (status.isGranted) {
        return true;
      } else {
        AppOverlay.showToast('请授予相册访问权限', level: BannerLevel.warning);
        return false;
      }
    } catch (e) {
      return false;
    }
  }

  static final DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();

  static Future<bool> checkStorgePermission() async {
    try {
      if (!Platform.isAndroid) {
        return true;
      }
      Permission permission = Permission.storage;
      final androidIndo = await deviceInfo.androidInfo;
      if (androidIndo.version.sdkInt >= 30) {
        permission = Permission.manageExternalStorage;
      }

      var status = await permission.status;
      if (status == PermissionStatus.granted) {
        return true;
      }
      status = await permission.request();
      if (status.isGranted) {
        return true;
      } else {
        AppOverlay.showToast('请授予文件访问权限', level: BannerLevel.warning);
        return false;
      }
    } catch (e) {
      return false;
    }
  }

  static Color convertHexColor(String hexColor) {
    hexColor = hexColor.replaceAll('#', '');
    if (hexColor.length == 4) {
      hexColor = '00$hexColor';
    }
    if (hexColor.length == 6) {
      final r = int.parse(hexColor.substring(0, 2), radix: 16);
      final g = int.parse(hexColor.substring(2, 4), radix: 16);
      final b = int.parse(hexColor.substring(4, 6), radix: 16);
      return Color.fromARGB(255, r, g, b);
    }
    if (hexColor.length == 8) {
      final a = int.parse(hexColor.substring(0, 2), radix: 16);
      final r = int.parse(hexColor.substring(2, 4), radix: 16);
      final g = int.parse(hexColor.substring(4, 6), radix: 16);
      final b = int.parse(hexColor.substring(6, 8), radix: 16);
      return Color.fromARGB(a, r, g, b);
    }
    return AppPalette.white;
  }

  static void copyToClipboard(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      AppOverlay.showToast('已复制到剪贴板', level: BannerLevel.success);
    } catch (e) {
      Log.logPrint(e);
      AppOverlay.showToast('复制到剪贴板失败: $e', level: BannerLevel.error);
    }
  }

  static Future<String?> getClipboard() async {
    try {
      final content = await Clipboard.getData(Clipboard.kTextPlain);
      if (content == null) {
        AppOverlay.showToast('无法读取剪贴板内容', level: BannerLevel.warning);
        return null;
      }
      return content.text;
    } catch (e) {
      Log.logPrint(e);
      AppOverlay.showToast('读取剪切板内容失败：$e', level: BannerLevel.error);
    }
    return null;
  }

  static bool isRegexFormat(String keyword) {
    return keyword.startsWith('/') && keyword.endsWith('/') && keyword.length > 2;
  }

  static String removeRegexFormat(String keyword) {
    return keyword.substring(1, keyword.length - 1);
  }

  static String parseFileSize(int size) {
    if (size < 1024) {
      return '$size B';
    }
    if (size < 1024 * 1024) {
      return '${(size / 1024).toStringAsFixed(2)} KB';
    }
    if (size < 1024 * 1024 * 1024) {
      return '${(size / 1024 / 1024).toStringAsFixed(2)} MB';
    }
    return '${(size / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
  }

  static double scaleValue({
    required double value,
    required double playerH,
    required double designH,
    double upSens = 0.8,
    double downSens = 0.5,
    required double minSize,
    required double maxSize,
  }) {
    if (designH <= 0 || minSize >= maxSize || playerH <= 0 || !playerH.isFinite) {
      return value;
    }
    final safeUpSens = upSens.clamp(0.0, 1.5);
    final safeDownSens = downSens.clamp(0.0, 1.0);
    final ratio = playerH / designH;
    final adjustedRatio = ratio > 1 ? math.pow(ratio, safeUpSens).toDouble() : 1 - (1 - ratio) * safeDownSens;
    final result = value * adjustedRatio;
    final clamped = result.clamp(minSize, maxSize);
    return clamped.roundToDouble();
  }
}

class TextEditItem {
  final String key;
  final String value;
  final String? label;
  final String? hintText;
  final TextValidate? validate;
  final bool obscureText;
  final bool allowToggleObscure;
  final bool enableSuggestions;
  final bool enableIMEPersonalizedLearning;
  final TextInputType? keyboardType;

  const TextEditItem({
    required this.key,
    this.value = '',
    this.label,
    this.hintText,
    this.validate,
    this.obscureText = false,
    this.allowToggleObscure = false,
    this.enableSuggestions = true,
    this.enableIMEPersonalizedLearning = true,
    this.keyboardType,
  });
}

class _BottomSheetCompactScope extends InheritedWidget {
  const _BottomSheetCompactScope({required this.compact, required super.child});

  final bool compact;

  @override
  bool updateShouldNotify(_BottomSheetCompactScope oldWidget) => compact != oldWidget.compact;
}
