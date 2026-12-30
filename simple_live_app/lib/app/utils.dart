import 'dart:io';
import 'dart:math' as math;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/app/utils/permission_handler.dart';
import 'package:simple_live_app/models/layout/live_room_panel_layout.dart';
import 'package:simple_live_app/widgets/settings/settings_number.dart';
import 'package:simple_live_app/requests/common_request.dart';
import 'package:url_launcher/url_launcher_string.dart';

typedef TextValidate = bool Function(String text);

class Utils {
  static late PackageInfo packageInfo;
  static DateFormat dateFormat = DateFormat("MM-dd HH:mm");
  static DateFormat dateFormatWithYear = DateFormat("yyyy-MM-dd HH:mm");
  static DateFormat timeFormat = DateFormat("HH:mm:ss");

  /// 处理时间
  static String parseTime(DateTime? dt) {
    return dt.formattedContextualDateTime();
  }

  /// 提示弹窗
  /// - `content` 内容
  /// - `title` 弹窗标题
  /// - `confirm` 确认按钮内容，留空为确定
  /// - `cancel` 取消按钮内容，留空为取消
  static Future<bool> showAlertDialog(
    String content, {
    String title = '',
    String confirm = '',
    String cancel = '',
    bool selectable = false,
    List<Widget>? actions,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    var result = await Get.dialog(
      AlertDialog(
        title: Text(title),
        content: Container(
          constraints: const BoxConstraints(maxHeight: 400),
          child: SingleChildScrollView(
            child: Padding(
              padding: AppStyle.edgeInsetsV8,
              child: selectable ? SelectableText(content) : Text(content),
            ),
          ),
        ),
        actions: [
          ...?actions,
          TextButton(
            onPressed: (() => Get.back(result: false)),
            child: Text(cancel.isEmpty ? "取消" : cancel),
          ),
          FilledButton(
            onPressed: (() => Get.back(result: true)),
            child: Text(confirm.isEmpty ? "确定" : confirm),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  /// 提示弹窗
  /// - `content` 内容
  /// - `title` 弹窗标题
  /// - `confirm` 确认按钮内容，留空为确定
  static Future<bool> showMessageDialog(
    String content, {
    String title = '',
    String confirm = '',
    bool selectable = false,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    var result = await Get.dialog(
      AlertDialog(
        title: Text(title),
        content: Padding(
          padding: AppStyle.edgeInsetsV8,
          child: selectable ? SelectableText(content) : Text(content),
        ),
        actions: [
          FilledButton(
            onPressed: (() => Get.back(result: true)),
            child: Text(confirm.isEmpty ? "确定" : confirm),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  /// 当前右侧面板的标题；没开时为 null（见 [isRightDialogOpen]）。
  static String? _rightDialogTitle;

  /// [title] 那块右侧面板此刻是否正挂着。
  ///
  /// 右侧面板走 `keepSingle`，同一时刻至多一块；换内容时新的 [showRightDialog]
  /// 会先改写标题，所以比较标题就能认出「现在挂的是不是这一块」，不会误关
  /// 别的面板（清晰度／线路等同样住在右侧）。
  ///
  /// 再叠一道 `checkExist`：`exitFull` 等地方会直接 `SmartDialog.dismiss()`，
  /// 没走 [hideRightDialog] 的关闭也要能从真实现场兜回来。
  static bool isRightDialogOpen(String title) =>
      _rightDialogTitle == title && SmartDialog.checkExist(dialogTypes: const {SmartAllDialogType.custom});

  static void showRightDialog({
    required String title,
    Function()? onDismiss,
    required Widget child,
    double width = 320,
    bool useSystem = false,
    double? matchWidth,
    double maxViewportFraction = kRightPanelMaxViewportFraction,
  }) {
    // 仅在输入框获焦时收起软键盘，避免抢走 PlayerShortcuts 的键盘焦点（否则 Q/G 再按收不起来）。
    final focus = FocusManager.instance.primaryFocus;
    if (focus?.context?.widget is EditableText) {
      focus?.unfocus();
    }
    // 记住此刻挂着的是哪块面板：右侧面板走 keepSingle，同一时刻至多一块。
    // 换内容时新的 showRightDialog 会先改写这里，所以它永远描述当前那块。
    _rightDialogTitle = title;
    SmartDialog.show(
      alignment: Alignment.topRight,
      // keepSingle：这块面板在语义上**只有一个**（`hideRightDialog` 收的就是
      // allCustom 全部），但没设 keepSingle 之前每次调用都往队列里追加一份，
      // 于是连点同一个入口（快捷键、或鼠标狂点条带上的清晰度/换台）会把面板
      // 一层层叠起来。设了之后重复调用改成**原地换内容**：已经开着「清晰度」
      // 时再按「换台」，是同一块面板换成换台列表，而不是盖第二块。
      // continueKeepSingle 让这种原地替换不再重放滑入动画——否则狂点时面板
      // 会反复抽动。
      keepSingle: useSystem ? null : true,
      nonAnimationTypes: const [
        SmartNonAnimationType.routeClose_nonAnimation,
        SmartNonAnimationType.continueKeepSingle,
      ],
      animationBuilder: (controller, child, animationParam) {
        //从右到左
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(controller.view),
          child: child,
        );
      },
      useSystem: useSystem,
      // 只用来清「当前面板」标记；调用方自己的 onDismiss 仍由返回键那条路径触发，
      // 不在这里转发，免得返回键把它调用两次。
      onDismiss: () {
        if (_rightDialogTitle == title) {
          _rightDialogTitle = null;
        }
      },
      maskColor: Colors.transparent,
      animationTime: const Duration(milliseconds: 200),
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        final mediaQuery = MediaQuery.of(context);
        final rightInset = mediaQuery.padding.right;
        final bottomInset = mediaQuery.viewInsets.bottom;
        final panelWidth = resolveRightPanelWidth(
          preferredWidth: width,
          viewportWidth: mediaQuery.size.width,
          rightInset: rightInset,
          matchWidth: matchWidth,
          maxViewportFraction: maxViewportFraction,
        );
        return Material(
          color: scheme.surfaceContainerHigh,
          elevation: 6,
          shadowColor: Colors.black38,
          borderRadius: const BorderRadius.horizontal(
            left: Radius.circular(M3EShape.largeIncreased),
          ),
          clipBehavior: Clip.antiAlias,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.35),
                ),
              ),
            ),
            child: SizedBox(
              width: panelWidth,
              child: Padding(
                padding: EdgeInsets.only(
                  top: mediaQuery.padding.top,
                  right: rightInset,
                  bottom: bottomInset > 0 ? bottomInset : mediaQuery.padding.bottom,
                ),
                // 只去掉已被上面 Padding 消化的安全区与键盘，保留 size / textScaler 等上下文。
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  removeBottom: true,
                  removeLeft: true,
                  removeRight: true,
                  child: MediaQuery.removeViewInsets(
                    context: context,
                    removeBottom: true,
                    child: SettingsNumberSliderScope(
                      inline: true,
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 6, 12, 6),
                            child: Row(
                              children: [
                                IconButton(
                                  style: AppStyle.iconButtonStyle(scheme),
                                  tooltip: "返回",
                                  onPressed: () {
                                    SmartDialog.dismiss(
                                      status: SmartStatus.allCustom,
                                    ).then((value) => onDismiss?.call());
                                  },
                                  icon: const Icon(Icons.arrow_back_rounded),
                                ),
                                AppStyle.hGap4,
                                Expanded(
                                  child: Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1),
                          Expanded(child: child),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// 关闭右侧面板并等待关闭完成（随后要开别的容器时用，避免与新的 show 竞态）。
  static Future<void> hideRightDialogAsync() async {
    _rightDialogTitle = null;
    await SmartDialog.dismiss(status: SmartStatus.allCustom);
  }

  static void hideRightDialog() {
    _rightDialogTitle = null;
    SmartDialog.dismiss(status: SmartStatus.allCustom);
  }

  /// 底部抽屉切换为紧凑横屏布局的高度阈值。
  static const double kCompactBottomSheetHeight = 520;

  /// 紧凑横屏底部抽屉最大高度占比（无键盘时）。
  static const double kCompactBottomSheetMaxHeightRatio = 0.88;

  /// 常规竖屏底部抽屉最大高度占比（保持与默认 9/16 一致，避免非 shrinkWrap 列表被拉高）。
  static const double kDefaultBottomSheetMaxHeightRatio = 9 / 16;

  /// 紧凑底部抽屉内单行列表项的最小高度。
  static const double kCompactBottomSheetTileHeight = 44;

  /// 读取当前上下文是否处于紧凑模式的底部抽屉中。
  ///
  /// 优先复用 [showBottomSheet] 算出的结果，避免与外层 `constraints.maxHeight` 判据错配；
  /// 在抽屉外调用时回退到屏幕高度阈值判断。
  static bool isCompactBottomSheetOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_BottomSheetCompactScope>();
    if (scope != null) {
      return scope.compact;
    }
    return MediaQuery.sizeOf(context).height < kCompactBottomSheetHeight;
  }

  static Future showBottomSheet({
    required String title,
    required Widget child,
    double maxWidth = 600,
    double? maxHeight,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    var result = await showModalBottomSheet(
      context: Get.context!,
      showDragHandle: false,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: BoxConstraints(maxWidth: maxWidth),
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final scheme = theme.colorScheme;
        final dragHandleColor =
            theme.bottomSheetTheme.dragHandleColor ?? scheme.onSurfaceVariant.withValues(alpha: 0.38);
        final dragHandleSize = theme.bottomSheetTheme.dragHandleSize ?? const Size(36, 4);
        return LayoutBuilder(
          builder: (context, constraints) {
            final mediaQuery = MediaQuery.of(context);
            final viewInsetsBottom = mediaQuery.viewInsets.bottom;
            final baseHeight = constraints.hasBoundedHeight ? constraints.maxHeight : mediaQuery.size.height;
            final availableHeight = (baseHeight - viewInsetsBottom).clamp(
              0.0,
              baseHeight,
            );
            final compact = baseHeight < kCompactBottomSheetHeight;
            final defaultMaxHeight = viewInsetsBottom > 0
                ? availableHeight
                : availableHeight * (compact ? kCompactBottomSheetMaxHeightRatio : kDefaultBottomSheetMaxHeightRatio);
            final effectiveMaxHeight = (maxHeight != null && viewInsetsBottom == 0)
                ? math.min(
                    defaultMaxHeight,
                    maxHeight.clamp(0.0, availableHeight),
                  )
                : defaultMaxHeight;
            final dragHandle = ExcludeSemantics(
              child: Container(
                width: dragHandleSize.width,
                height: dragHandleSize.height,
                decoration: BoxDecoration(
                  color: dragHandleColor,
                  borderRadius: BorderRadius.circular(
                    dragHandleSize.height / 2,
                  ),
                ),
              ),
            );
            final closeButton = IconButton(
              style: AppStyle.iconButtonStyle(scheme),
              iconSize: compact ? 20 : 24,
              tooltip: "关闭",
              onPressed: Get.back,
              icon: const Icon(Remix.close_line),
            );
            final header = compact
                ? Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: dragHandle,
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: kMinInteractiveDimension,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
                          child: Row(
                            children: [
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                    top: 9,
                                    bottom: 2,
                                  ),
                                  child: Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                              closeButton,
                            ],
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 2),
                        child: dragHandle,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 8, 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            closeButton,
                          ],
                        ),
                      ),
                    ],
                  );
            final body = Padding(
              padding: EdgeInsets.only(
                bottom: viewInsetsBottom > 0 ? 8 : BottomPadding.of(context, minimum: 0),
              ),
              child: child,
            );
            return Padding(
              padding: EdgeInsets.only(bottom: viewInsetsBottom),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: effectiveMaxHeight),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    header,
                    const Divider(height: 1),
                    Flexible(
                      child: _BottomSheetCompactScope(
                        compact: compact,
                        child: compact
                            ? ListTileTheme.merge(
                                visualDensity: VisualDensity.compact,
                                minTileHeight: kCompactBottomSheetTileHeight,
                                child: body,
                              )
                            : body,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    return result;
  }

  /// 文本编辑的弹窗
  static Future<String?> showEditTextDialog(
    String content, {
    String title = '',
    String? hintText,
    String confirm = '',
    String cancel = '',
    TextValidate? validate,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final TextEditingController textEditingController = TextEditingController(
      text: content,
    );
    void submit() {
      if (validate != null && !validate(textEditingController.text)) {
        return;
      }
      Get.back(result: textEditingController.text);
    }

    var result = await Get.dialog<String?>(
      AlertDialog(
        title: Text(title),
        content: Padding(
          padding: AppStyle.edgeInsetsT12,
          child: TextField(
            controller: textEditingController,
            textInputAction: TextInputAction.done,
            autocorrect: false,
            onSubmitted: (_) => submit(),
            decoration: InputDecoration(hintText: hintText ?? title),
            autofocus: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: Get.back,
            child: Text(cancel.isEmpty ? "取消" : cancel),
          ),
          FilledButton(
            onPressed: submit,
            child: Text(confirm.isEmpty ? "确定" : confirm),
          ),
        ],
      ),
    );
    textEditingController.dispose();
    return result;
  }

  /// 多行文本编辑的弹窗
  static Future<Map<String, String>?> showEditTextsDialog(
    List<TextEditItem> items, {
    String title = '',
    String confirm = '',
    String cancel = '',
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final controllers = items.map((item) => TextEditingController(text: item.value)).toList();
    final obscured = items.map((item) => item.obscureText).toList();
    void submit() {
      for (int i = 0; i < items.length; i++) {
        final validate = items[i].validate;
        if (validate != null && !validate(controllers[i].text)) {
          return;
        }
      }
      Get.back(
        result: {
          for (int i = 0; i < items.length; i++) items[i].key: controllers[i].text,
        },
      );
    }

    final result = await Get.dialog<Map<String, String>>(
      StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            title: Text(title),
            content: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (int i = 0; i < items.length; i++) ...[
                    if (i > 0) const SizedBox(height: 12),
                    TextField(
                      controller: controllers[i],
                      autofocus: i == 0,
                      obscureText: obscured[i],
                      keyboardType: items[i].keyboardType,
                      autocorrect: false,
                      enableSuggestions: items[i].enableSuggestions,
                      enableIMEPersonalizedLearning: items[i].enableIMEPersonalizedLearning,
                      textInputAction: i == items.length - 1 ? TextInputAction.done : TextInputAction.next,
                      onSubmitted: i == items.length - 1 ? (_) => submit() : null,
                      decoration: InputDecoration(
                        labelText: items[i].label,
                        hintText: items[i].hintText,
                        suffixIcon: items[i].allowToggleObscure
                            ? IconButton(
                                tooltip: obscured[i] ? '显示内容' : '隐藏内容',
                                icon: Icon(
                                  obscured[i] ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                                  size: 20,
                                ),
                                onPressed: () => setState(() => obscured[i] = !obscured[i]),
                              )
                            : null,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: Get.back,
                child: Text(cancel.isEmpty ? '取消' : cancel),
              ),
              FilledButton(
                onPressed: submit,
                child: Text(confirm.isEmpty ? '确定' : confirm),
              ),
            ],
          );
        },
      ),
    );
    for (final controller in controllers) {
      controller.dispose();
    }
    return result;
  }

  static Future<T?> showOptionDialog<T>(
    List<T> contents,
    T value, {
    String title = '',
  }) async {
    var result = await Get.dialog(
      SimpleDialog(
        title: Text(title),
        children: [
          RadioGroup<T>(
            groupValue: value,
            onChanged: (e) {
              Get.back(result: e);
            },
            child: Column(
              children: contents
                  .map(
                    (e) => RadioListTile<T>(title: Text(e.toString()), value: e),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
    return result;
  }

  static Future<T?> showInformationHelpDialog<T>({
    required List<Widget> content,
    Widget? title,
    List<Widget>? actions,
  }) async {
    var result = await Get.dialog(
      AlertDialog(
        title: title ?? const Text("帮助"),
        scrollable: true,
        content: SingleChildScrollView(child: ListBody(children: content)),
        actions: actions ?? [TextButton(onPressed: Get.back, child: const Text("确定"))],
      ),
    );
    return result;
  }

  /// 桌面端「返回」：优先关闭 SmartDialog 弹窗，否则收起当前页。
  ///
  /// 原先这份逻辑长在 `main.dart` 的 `MyApp.appBack`，现在搬到这里、`MyApp` 改成
  /// 委托一行。搬的原因是直播间快捷键挂件也要用它（「退出/关闭播放器」的最后一级），
  /// 而它绝不能 import `main.dart`：`main → app_pages → live_room_page → 挂件`
  /// 已经是一条 import 链，反向再指回去就是循环。
  ///
  /// SmartDialog 的 useSystem 弹窗由 Navigator 路由承载，若被 `Get.back()` 直接
  /// 弹出，后续 dismiss 会再次 pop 导致 Navigator 状态异常——所以弹窗必须先自己关。
  static void appBack() {
    if (SmartDialog.checkExist()) {
      SmartDialog.dismiss(status: SmartStatus.smart);
      return;
    }
    // 用 maybePop 而不是 back：PopScope 只对 maybePop 生效，裸 pop 会绕过它。
    // 直播间页多开时靠 PopScope 拦下第一下返回（只收起其余几路），用 back 会
    // 直接把整页弹掉、四路一起销毁。
    Get.key.currentState?.maybePop();
  }

  static Future showStatement() async {
    var text = await rootBundle.loadString("assets/statement.txt");

    var result = await showAlertDialog(
      text,
      selectable: true,
      title: "免责声明",
      confirm: "已阅读并同意",
      cancel: "退出",
    );
    if (!result) {
      exit(0);
    }
  }

  static Future<T?> showMapOptionDialog<T>(
    Map<T, String> contents,
    T value, {
    String title = '',
  }) async {
    var result = await Get.dialog(
      SimpleDialog(
        title: Text(title),
        children: [
          RadioGroup<T>(
            groupValue: value,
            onChanged: (e) {
              Get.back(result: e);
            },
            child: Column(
              children: contents.keys
                  .map(
                    (e) => RadioListTile<T>(
                      title: Text((contents[e] ?? '-').tr),
                      value: e,
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
    return result;
  }

  static void checkUpdate({bool showMsg = false}) async {
    try {
      int currentVer = Utils.parseVersion(packageInfo.version);
      CommonRequest request = CommonRequest();
      var versionInfo = await request.checkUpdate();
      if (versionInfo.versionNum > currentVer) {
        Get.dialog(
          AlertDialog(
            title: Text(
              "发现新版本 ${versionInfo.version}",
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18),
            ),
            content: Text(
              versionInfo.versionDesc,
              style: const TextStyle(fontSize: 14, height: 1.4),
            ),
            actionsPadding: AppStyle.edgeInsetsH12,
            actions: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () {
                        Get.back();
                      },
                      child: const Text("取消", maxLines: 1, softWrap: false),
                    ),
                  ),
                  AppStyle.hGap12,
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(elevation: 0),
                      onPressed: () {
                        launchUrlString(
                          versionInfo.downloadUrl,
                          mode: LaunchMode.externalApplication,
                        );
                      },
                      child: const Text("更新", maxLines: 1, softWrap: false),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      } else {
        if (showMsg) {
          SmartDialog.showToast("当前已经是最新版本了");
        }
      }
    } catch (e) {
      Log.logPrint(e);
      if (showMsg) {
        SmartDialog.showToast("检查更新失败");
      }
    }
  }

  static int parseVersion(String version) {
    var sp = version.split('.');
    var num = "";
    for (var item in sp) {
      num = num + item.padLeft(2, '0');
    }
    return int.parse(num);
  }

  static String onlineToString(int num) {
    return num.humanizedCompact(locale: 'zh_CN');
  }

  /// 检查相册权限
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
        SmartDialog.showToast("请授予相册访问权限");
        return false;
      }
    } catch (e) {
      return false;
    }
  }

  static final DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();

  /// 检查文件权限
  static Future<bool> checkStorgePermission() async {
    try {
      if (!Platform.isAndroid) {
        return true;
      }
      Permission permission = Permission.storage;
      var androidIndo = await deviceInfo.androidInfo;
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
        SmartDialog.showToast("请授予文件访问权限");
        return false;
      }
    } catch (e) {
      return false;
    }
  }

  ///16进制颜色转换
  static Color convertHexColor(String hexColor) {
    hexColor = hexColor.replaceAll("#", "");
    if (hexColor.length == 4) {
      hexColor = "00$hexColor";
    }

    if (hexColor.length == 6) {
      var R = int.parse(hexColor.substring(0, 2), radix: 16);
      var G = int.parse(hexColor.substring(2, 4), radix: 16);
      var B = int.parse(hexColor.substring(4, 6), radix: 16);
      return Color.fromARGB(255, R, G, B);
    }
    if (hexColor.length == 8) {
      var A = int.parse(hexColor.substring(0, 2), radix: 16);
      var R = int.parse(hexColor.substring(2, 4), radix: 16);
      var G = int.parse(hexColor.substring(4, 6), radix: 16);
      var B = int.parse(hexColor.substring(6, 8), radix: 16);

      return Color.fromARGB(A, R, G, B);
    }

    return Colors.white;
  }

  /// 复制内容到剪贴板
  static void copyToClipboard(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      SmartDialog.showToast("已复制到剪贴板");
    } catch (e) {
      Log.logPrint(e);
      SmartDialog.showToast("复制到剪贴板失败: $e");
    }
  }

  /// 获取剪贴板内容
  static Future<String?> getClipboard() async {
    try {
      var content = await Clipboard.getData(Clipboard.kTextPlain);
      if (content == null) {
        SmartDialog.showToast("无法读取剪贴板内容");
        return null;
      }
      return content.text;
    } catch (e) {
      Log.logPrint(e);
      SmartDialog.showToast("读取剪切板内容失败：$e");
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
      return "$size B";
    }
    if (size < 1024 * 1024) {
      return "${(size / 1024).toStringAsFixed(2)} KB";
    }
    if (size < 1024 * 1024 * 1024) {
      return "${(size / 1024 / 1024).toStringAsFixed(2)} MB";
    }
    return "${(size / 1024 / 1024 / 1024).toStringAsFixed(2)} GB";
  }

  /// 随屏幕缩放比例调整
  static double scaleValue({
    required double value,
    required double playerH,
    required double designH,
    double upSens = 0.8,
    double downSens = 0.5,
    required double minSize,
    required double maxSize,
  }) {
    // 布局期可能出现 0 / 未确定的尺寸，按「不缩放」兜底，避免算出异常字号
    if (designH <= 0 || minSize >= maxSize || playerH <= 0 || !playerH.isFinite) {
      return value;
    }
    // 限制
    double safeUpSens = upSens.clamp(0.0, 1.5);
    double safeDownSens = downSens.clamp(0.0, 1.0);
    var ratio = playerH / designH;
    // 双向控制放缩比率
    var adjustedRatio = ratio > 1 ? math.pow(ratio, safeUpSens).toDouble() : 1 - (1 - ratio) * safeDownSens;

    var result = value * adjustedRatio;
    var clamped = result.clamp(minSize, maxSize);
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
