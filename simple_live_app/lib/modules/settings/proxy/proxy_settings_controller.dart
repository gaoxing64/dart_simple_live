import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/services/proxy/proxy_models.dart';
import 'package:simple_live_app/services/proxy/proxy_service.dart';
import 'package:simple_live_app/services/secure_vault_service.dart';

class ProxySettingsController extends GetxController {
  final TextEditingController hostController = TextEditingController();
  final TextEditingController portController = TextEditingController();
  final TextEditingController usernameController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final TextEditingController bypassController = TextEditingController();

  final RxInt selectedMode = ProxyMode.system.storageValue.obs;
  final RxInt selectedProtocol = ProxyProtocol.http.storageValue.obs;
  final RxBool obscurePassword = true.obs;
  final RxnString hostError = RxnString();
  final RxnString portError = RxnString();
  final RxBool isSaving = false.obs;
  final RxBool isTesting = false.obs;
  final Rxn<ProxyConnectivityResult> testResult = Rxn<ProxyConnectivityResult>();

  AppSettingsController get _settings => AppSettingsController.instance;
  ProxyService get _proxyService => ProxyService.instance;

  @override
  void onInit() {
    super.onInit();
    selectedMode.value = _settings.proxyMode.value;
    selectedProtocol.value = _settings.proxyType.value;
    hostController.text = _settings.proxyHost.value;
    portController.text = _settings.proxyPort.value.toString();
    bypassController.text = _settings.proxyBypass.value;
    final creds = SecureVaultService.maybeInstance?.getProxyCredentials() ?? const ProxyCredentials();
    usernameController.text = creds.username;
    passwordController.text = creds.password;
  }

  @override
  void onClose() {
    hostController.dispose();
    portController.dispose();
    usernameController.dispose();
    passwordController.dispose();
    bypassController.dispose();
    super.onClose();
  }

  Future<void> setMode(int mode) async {
    final normalized = ProxyMode.fromStorage(mode).storageValue;
    selectedMode.value = normalized;
    _settings.setProxyMode(normalized);
    testResult.value = null;
    await _proxyService.apply(forceRedetectSystem: normalized == ProxyMode.system.storageValue);
  }

  void setProtocol(int type) {
    selectedProtocol.value = ProxyProtocol.fromStorage(type).storageValue;
  }

  void toggleObscurePassword() {
    obscurePassword.value = !obscurePassword.value;
  }

  Future<void> redetectSystemProxy() async {
    await _proxyService.apply(forceRedetectSystem: true);
    SmartDialog.showToast('已重新检测系统代理');
  }

  Future<bool> saveAndApplyCustom() async {
    FocusManager.instance.primaryFocus?.unfocus();
    hostError.value = null;
    portError.value = null;

    final rawHost = hostController.text.trim();
    final rawPort = portController.text.trim();

    if (rawHost.isEmpty) {
      hostError.value = '请输入代理服务器地址';
    } else if (rawHost.contains('://') || rawHost.contains('/')) {
      hostError.value = '请仅填写主机名或 IP，不要包含协议头或路径';
    }
    final port = int.tryParse(rawPort);
    if (port == null || port < 1 || port > 65535) {
      portError.value = '端口范围必须为 1–65535';
    }
    if (hostError.value != null || portError.value != null || port == null) {
      return false;
    }

    isSaving.value = true;
    try {
      _settings.setProxyType(selectedProtocol.value);
      _settings.setProxyHost(rawHost);
      _settings.setProxyPort(port);
      _settings.setProxyBypass(bypassController.text);

      final user = usernameController.text.trim();
      final pass = passwordController.text;
      final vault = SecureVaultService.maybeInstance;
      if (vault != null) {
        if (user.isEmpty && pass.isEmpty) {
          await vault.clearProxyCredentials();
        } else {
          await vault.setProxyCredentials(username: user, password: pass);
        }
      }

      if (selectedMode.value != ProxyMode.custom.storageValue) {
        selectedMode.value = ProxyMode.custom.storageValue;
        _settings.setProxyMode(ProxyMode.custom.storageValue);
      }

      await _proxyService.apply();
      SmartDialog.showToast('代理配置已保存并生效');
      return true;
    } finally {
      isSaving.value = false;
    }
  }

  Future<void> saveBypassRules() async {
    FocusManager.instance.primaryFocus?.unfocus();
    _settings.setProxyBypass(bypassController.text);
    await _proxyService.apply();
    SmartDialog.showToast('绕过规则已保存并生效');
  }

  Future<void> runConnectivityTest() async {
    if (isTesting.value) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    isTesting.value = true;
    try {
      testResult.value = await _proxyService.testConnectivity();
    } finally {
      isTesting.value = false;
    }
  }
}
