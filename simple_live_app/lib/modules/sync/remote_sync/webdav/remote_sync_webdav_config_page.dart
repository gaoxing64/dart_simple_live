import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/remote_sync_webdav_controller.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';

class RemoteSyncWebDAVConfigPage extends StatefulWidget {
  const RemoteSyncWebDAVConfigPage({super.key});

  @override
  State<RemoteSyncWebDAVConfigPage> createState() => _RemoteSyncWebDAVConfigPageState();
}

class _RemoteSyncWebDAVConfigPageState extends State<RemoteSyncWebDAVConfigPage> {
  late final TextEditingController _urlController;
  late final TextEditingController _userNameController;
  late final TextEditingController _passwordController;

  @override
  void initState() {
    _urlController = TextEditingController();
    _userNameController = TextEditingController();
    _passwordController = TextEditingController();
    super.initState();
  }

  @override
  void dispose() {
    _urlController.dispose();
    _userNameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit(RemoteSyncWebDAVController controller) {
    FocusManager.instance.primaryFocus?.unfocus();
    M3EHaptics.light();
    controller.doWebDAVLogin(
      _urlController.text.trim(),
      _userNameController.text.trim(),
      _passwordController.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text("WebDAV 账号配置"),
        centerTitle: true,
        actions: [
          IconButton(
            style: AppStyle.iconButtonStyle(scheme),
            tooltip: "帮助",
            icon: const Icon(Icons.help_outline_rounded),
            onPressed: () {
              FocusManager.instance.primaryFocus?.unfocus();
              Utils.showInformationHelpDialog(
                content: [
                  const Text("此功能可以将您的数据备份到 WebDAV 服务器中或者进行数据恢复。\n"),
                  const Text("WebDAV 服务器地址请以 http:// 或 https:// 开头，如坚果云（点击复制）："),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: InkWell(
                      borderRadius: M3EShape.radiusSmall,
                      onTap: () {
                        Clipboard.setData(const ClipboardData(text: "https://dav.jianguoyun.com/dav/"));
                        SmartDialog.showToast("复制成功");
                      },
                      child: Padding(
                        padding: AppStyle.edgeInsetsA8,
                        child: Text(
                          "https://dav.jianguoyun.com/dav/",
                          style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          AppStyle.hGap4,
        ],
      ),
      body: GetX<RemoteSyncWebDAVController>(
        builder: (controller) {
          return SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              BottomPadding.of(context, minimum: 24),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: SettingsCard(
                  child: Padding(
                    padding: AppStyle.edgeInsetsA20,
                    child: AutofillGroup(
                      onDisposeAction: AutofillContextAction.cancel,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _urlController,
                            keyboardType: TextInputType.url,
                            autofillHints: const [AutofillHints.url],
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            decoration: InputDecoration(
                              labelText: "WebDAV 服务器地址",
                              hintText: "请以 http:// 或 https:// 开头",
                              prefixIcon: const Icon(Icons.public_rounded),
                              suffixIcon: IconButton(
                                tooltip: "清空",
                                onPressed: _urlController.clear,
                                icon: const Icon(Icons.cancel_rounded, size: 18),
                              ),
                            ),
                          ),
                          AppStyle.vGap12,
                          TextField(
                            controller: _userNameController,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.username, AutofillHints.email],
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            decoration: InputDecoration(
                              labelText: "账号",
                              prefixIcon: const Icon(Icons.account_circle_outlined),
                              suffixIcon: IconButton(
                                tooltip: "清空",
                                onPressed: _userNameController.clear,
                                icon: const Icon(Icons.cancel_rounded, size: 18),
                              ),
                            ),
                          ),
                          AppStyle.vGap12,
                          TextField(
                            controller: _passwordController,
                            obscureText: controller.passwordVisible.value,
                            autofillHints: const [AutofillHints.password],
                            textInputAction: TextInputAction.done,
                            autocorrect: false,
                            onSubmitted: (_) => _submit(controller),
                            decoration: InputDecoration(
                              labelText: "密码",
                              prefixIcon: const Icon(Icons.lock_outline_rounded),
                              suffixIcon: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: "清空",
                                    onPressed: _passwordController.clear,
                                    icon: const Icon(Icons.cancel_rounded, size: 18),
                                  ),
                                  IconButton(
                                    tooltip: controller.passwordVisible.value ? "显示密码" : "隐藏密码",
                                    onPressed: controller.changePasswordVisible,
                                    icon: Icon(
                                      controller.passwordVisible.value
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                      size: 20,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          AppStyle.vGap24,
                          FilledButton(
                            onPressed: () => _submit(controller),
                            child: const Text("登录"),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
