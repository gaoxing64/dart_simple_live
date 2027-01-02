import 'package:get/get.dart';
import 'package:simple_live_app/app/controller/base_controller.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/prism/app_dialogs.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/common/backup_crypto.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/common/sync_mode.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/executor/sync_executor.dart';
import 'package:simple_live_app/requests/webdav_client.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/services/migration_service.dart';
import 'package:simple_live_app/services/secure_vault_service.dart';

class RemoteSyncWebDAVController extends BaseController {
  // ui
  var passwordVisible = true.obs;

  // ui-用户选择是否同步（账号同步默认关闭，开启时需设置备份加密口令）
  var isSyncFollows = true.obs;
  var isSyncHistories = true.obs;
  var isSyncBlockWord = true.obs;
  var isSyncAccount = false.obs;
  var isSyncSetting = true.obs;
  var hasBackupPassphrase = false.obs;

  DAVClient? davClient;
  var user = "--".obs;
  var lastRecoverTime = "--".obs;
  var lastUploadTime = "--".obs;
  var uri = "";
  var password = "";
  var webDavBackupDirectory = "/golive_app".obs;

  @override
  void onInit() {
    doWebDAVInit();
    super.onInit();
  }

  void _refreshPassphraseState() {
    hasBackupPassphrase.value = SecureVaultService.maybeInstance?.hasBackupPassphrase() ?? false;
  }

  Future<void> setWebDavBackupDirectory({required String newDirectory}) async {
    if (newDirectory == webDavBackupDirectory.value) {
      return;
    }
    final filePathCheck = RegExp(r'^/([^/]+)(/[^/]+)*$');
    if (!filePathCheck.hasMatch(newDirectory)) {
      AppOverlay.showToast("请输入正确的文件路径");
      return;
    }
    webDavBackupDirectory.value = newDirectory;
    await SecureVaultService.maybeInstance?.setWebDavDirectory(newDirectory);
    davClient = DAVClient(
      uri,
      user.value,
      password,
      webDAVDirectory: webDavBackupDirectory.value,
    );
  }

  void doWebDAVInit() {
    _refreshPassphraseState();
    final creds = SecureVaultService.maybeInstance?.getWebDavCredentials() ?? const WebDavCredentials();
    uri = creds.uri;
    if (uri.isEmpty) {
      notLogin.value = true;
      davClient = null;
    } else {
      user.value = creds.user;
      password = creds.password;
      webDavBackupDirectory.value = creds.directory;
      davClient = DAVClient(
        uri,
        user.value,
        password,
        webDAVDirectory: webDavBackupDirectory.value,
      );
      lastRecoverTime.value = Utils.parseTime(
        DateTime.fromMillisecondsSinceEpoch(
          LocalStorageService.instance.getValue(
            LocalStorageService.kWebDAVLastRecoverTime,
            DateTime(2026, 1, 1).millisecondsSinceEpoch,
          ),
        ),
      );
      lastUploadTime.value = Utils.parseTime(
        DateTime.fromMillisecondsSinceEpoch(
          LocalStorageService.instance.getValue(
            LocalStorageService.kWebDAVLastUploadTime,
            DateTime.now().millisecondsSinceEpoch,
          ),
        ),
      );
      checkIsLogin();
    }
  }

  Future<void> checkIsLogin() async {
    try {
      final client = davClient;
      if (client == null) {
        notLogin.value = true;
        return;
      }
      final value = await client.pingCompleter.future;
      notLogin.value = !value;
    } catch (e) {
      Log.e(LogSanitizer.sanitizeError(e), StackTrace.current);
      notLogin.value = true;
    }
  }

  Future<void> doWebDAVLogin(String webDAVUri, String webDAVUser, String webDAVPassword) async {
    if (webDAVUri.isEmpty) {
      AppOverlay.showToast("请输入 WebDAV 服务器地址");
      return;
    }
    if (!DAVClient.isHttpsUri(webDAVUri)) {
      final parsed = Uri.tryParse(webDAVUri.trim());
      if (parsed == null || parsed.scheme.toLowerCase() != 'http') {
        AppOverlay.showToast("服务器地址须以 https:// 或 http:// 开头");
        return;
      }
      final confirmed = await Utils.showAlertDialog(
        "当前使用 HTTP 明文连接，WebDAV 账号密码与未加密备份会在网络中明文传输。\n"
        "强烈建议改用 HTTPS；仅建议在可信局域网内继续使用。",
        title: "明文传输风险提示",
        confirm: "仍要继续",
      );
      if (!confirmed) {
        return;
      }
    }

    davClient = DAVClient(
      webDAVUri,
      webDAVUser,
      webDAVPassword,
      webDAVDirectory: webDavBackupDirectory.value,
    );
    await checkIsLogin();
    if (!notLogin.value) {
      uri = webDAVUri;
      user.value = webDAVUser;
      password = webDAVPassword;
      await SecureVaultService.maybeInstance?.setWebDavCredentials(
        uri: webDAVUri,
        user: webDAVUser,
        password: webDAVPassword,
        directory: webDavBackupDirectory.value,
      );
      AppRouter.pop();
      AppHaptics.success();
      AppOverlay.showToast("登录成功！");
    } else {
      davClient = null;
      AppHaptics.warning();
      AppOverlay.showToast("WebDAV账号密码验证失败，请重新输入！");
    }
  }

  @override
  Future<void> onLogout() async {
    var result = await Utils.showAlertDialog("确定要登出WebDAV账号？", title: "退出登录");
    if (result) {
      await SecureVaultService.maybeInstance?.clearWebDavCredentials();
      uri = "";
      user.value = "--";
      password = "";
      davClient = null;
      notLogin.value = true;
    }
  }

  /// 设置或修改 WebDAV 备份加密口令（仅存本机加密库，绝不上传至云端）。
  Future<bool> configureBackupPassphrase({bool forRestore = false}) async {
    final fields = await AppDialogs.showEditTexts(
      [
        const PrismTextEditItem(
          key: 'passphrase',
          label: '备份加密口令',
          hintText: '至少 6 位，请妥善保存（忘记无法找回）',
          obscureText: true,
          allowToggleObscure: true,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
        ),
        if (!forRestore)
          const PrismTextEditItem(
            key: 'confirm',
            label: '确认口令',
            hintText: '再次输入同一口令',
            obscureText: true,
            allowToggleObscure: true,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
          ),
      ],
      title: forRestore ? '输入备份解密口令' : '设置备份加密口令',
    );
    if (fields == null) {
      return false;
    }
    final passphrase = fields['passphrase'] ?? '';
    if (passphrase.isEmpty) {
      AppOverlay.showToast("口令不能为空");
      return false;
    }
    if (!forRestore) {
      if (passphrase.length < 6) {
        AppOverlay.showToast("加密口令至少需要 6 个字符");
        return false;
      }
      if (passphrase != (fields['confirm'] ?? '')) {
        AppOverlay.showToast("两次输入的口令不一致");
        return false;
      }
    }
    await SecureVaultService.maybeInstance?.setBackupPassphrase(passphrase);
    _refreshPassphraseState();
    AppOverlay.showToast(forRestore ? "已保存解密口令" : "备份加密口令已设置");
    return true;
  }

  Future<void> clearBackupPassphrase() async {
    final confirmed = await Utils.showAlertDialog(
      "清除本机口令后，不会删除云端加密备份，但下次恢复或同步账号时需重新输入。",
      title: "清除本机加密口令",
      confirm: "清除",
    );
    if (!confirmed) {
      return;
    }
    await SecureVaultService.maybeInstance?.clearBackupPassphrase();
    _refreshPassphraseState();
    if (isSyncAccount.value) {
      isSyncAccount.value = false;
    }
  }

  Future<void> doWebDAVUpload() async {
    if (davClient == null) {
      AppOverlay.showToast("请先登录 WebDAV");
      return;
    }
    if (isSyncAccount.value && !(SecureVaultService.maybeInstance?.hasBackupPassphrase() ?? false)) {
      final ok = await configureBackupPassphrase();
      if (!ok) {
        return;
      }
    }
    AppOverlay.showLoading(msg: "正在上传到云端");
    try {
      final result = await _sync(mode: SyncMode.uploadAll);
      AppOverlay.dismissLoading();
      DateTime uploadTime = DateTime.now();
      lastUploadTime.value = Utils.parseTime(uploadTime);
      LocalStorageService.instance
          .setValue(LocalStorageService.kWebDAVLastUploadTime, uploadTime.millisecondsSinceEpoch);
      if (result.uploadedEncrypted && result.fetchedLegacyPlaintext) {
        final removeLegacy = await Utils.showAlertDialog(
          "已成功上传加密备份（golive_backup.enc）。检测到云端仍留有旧版未加密的 backup.zip，是否立即删除？",
          title: "清理旧版明文备份",
          confirm: "删除",
          cancel: "保留",
        );
        if (removeLegacy) {
          await davClient?.deleteLegacyBackup();
        }
      }
    } on BackupPassphraseRequiredException catch (e) {
      AppOverlay.dismissLoading();
      AppOverlay.showToast(e.message);
    } on BackupCryptoException catch (e) {
      AppOverlay.dismissLoading();
      AppOverlay.showToast(e.message);
    } catch (e, s) {
      Log.e("备份失败：${LogSanitizer.sanitizeError(e)}", s);
      AppOverlay.dismissLoading();
      AppOverlay.showToast("上传失败");
    }
  }

  Future<void> doWebDAVRecovery({int retryCount = 0}) async {
    if (davClient == null) {
      AppOverlay.showToast("请先登录 WebDAV");
      return;
    }
    AppOverlay.showLoading(msg: "正在恢复到本地");
    try {
      final result = await _sync(mode: SyncMode.recoveryAll);
      AppOverlay.dismissLoading();
      AppOverlay.showToast('同步完成');
      DateTime syncTime = DateTime.now();
      lastRecoverTime.value = Utils.parseTime(syncTime);
      LocalStorageService.instance
          .setValue(LocalStorageService.kWebDAVLastRecoverTime, syncTime.millisecondsSinceEpoch);
      if (result.fetchedLegacyPlaintext) {
        AppOverlay.showToast('检测到旧版未加密备份，建议设置口令后重新上传升级');
      }
    } on BackupPassphraseRequiredException {
      AppOverlay.dismissLoading();
      if (retryCount >= 3) {
        AppOverlay.showToast('口令尝试次数过多，请检查后重试');
        return;
      }
      final entered = await configureBackupPassphrase(forRestore: true);
      if (entered) {
        await doWebDAVRecovery(retryCount: retryCount + 1);
      }
    } on BackupCryptoException catch (e) {
      AppOverlay.dismissLoading();
      AppOverlay.showToast(e.message);
    } catch (e, s) {
      Log.e("恢复数据：${LogSanitizer.sanitizeError(e)}", s);
      AppOverlay.dismissLoading();
      AppOverlay.showToast('同步失败');
    }
  }

  Future<void> doWebDAVBidirectional() async {
    if (davClient == null) {
      AppOverlay.showToast("请先登录 WebDAV");
      return;
    }
    if (isSyncAccount.value && !(SecureVaultService.maybeInstance?.hasBackupPassphrase() ?? false)) {
      final ok = await configureBackupPassphrase();
      if (!ok) {
        return;
      }
    }
    AppOverlay.showLoading(msg: "正在双向同步数据");
    try {
      final result = await _sync(mode: SyncMode.bidirectional);
      AppOverlay.dismissLoading();
      AppOverlay.showToast('同步完成');
      DateTime syncTime = DateTime.now();
      lastRecoverTime.value = Utils.parseTime(syncTime);
      LocalStorageService.instance
          .setValue(LocalStorageService.kWebDAVLastRecoverTime, syncTime.millisecondsSinceEpoch);
      LocalStorageService.instance.setValue(LocalStorageService.kWebDAVLastUploadTime, syncTime.millisecondsSinceEpoch);
      if (result.uploadedEncrypted && result.fetchedLegacyPlaintext) {
        final removeLegacy = await Utils.showAlertDialog(
          "已升级为加密备份（golive_backup.enc）。检测到云端仍留有旧版未加密的 backup.zip，是否立即删除？",
          title: "清理旧版明文备份",
          confirm: "删除",
          cancel: "保留",
        );
        if (removeLegacy) {
          await davClient?.deleteLegacyBackup();
        }
      }
    } on BackupPassphraseRequiredException {
      AppOverlay.dismissLoading();
      final entered = await configureBackupPassphrase(forRestore: true);
      if (entered) {
        await doWebDAVBidirectional();
      }
    } on BackupCryptoException catch (e) {
      AppOverlay.dismissLoading();
      AppOverlay.showToast(e.message);
    } catch (e, s) {
      Log.e("双向同步数据：${LogSanitizer.sanitizeError(e)}", s);
      AppOverlay.dismissLoading();
      AppOverlay.showToast('双向同步失败');
    }
  }

  Future<SyncResult> _sync({required SyncMode mode}) async {
    final passphrase = SecureVaultService.maybeInstance?.getBackupPassphrase() ?? '';
    SyncExecutor.instance.buildExecutorAttr(
      davClient!,
      isSyncFollows: isSyncFollows.value,
      isSyncHistories: isSyncHistories.value,
      isSyncAccount: isSyncAccount.value,
      isSyncBlockWord: isSyncBlockWord.value,
      isSyncSetting: isSyncSetting.value,
      passphrase: passphrase,
    );
    final result = await SyncExecutor.instance.sync(mode);
    await MigrationService.migrateDataByVersion();
    return result;
  }

  void changePasswordVisible() {
    passwordVisible.value = !passwordVisible.value;
  }

  void changeIsSyncFollows() {
    isSyncFollows.value = !isSyncFollows.value;
  }

  void changeIsSyncHistories() {
    isSyncHistories.value = !isSyncHistories.value;
  }

  void changeIsSyncBlockWord() {
    isSyncBlockWord.value = !isSyncBlockWord.value;
  }

  Future<void> changeIsSyncAccount() async {
    if (!isSyncAccount.value) {
      final hasPassphrase = SecureVaultService.maybeInstance?.hasBackupPassphrase() ?? false;
      if (!hasPassphrase) {
        final ok = await configureBackupPassphrase();
        if (!ok) {
          return;
        }
      }
      isSyncAccount.value = true;
    } else {
      isSyncAccount.value = false;
    }
  }

  void changeIsSyncSetting() {
    isSyncSetting.value = !isSyncSetting.value;
  }
}
