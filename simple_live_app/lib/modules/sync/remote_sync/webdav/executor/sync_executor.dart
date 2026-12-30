import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/common/backup_crypto.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/common/sync_mode.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/interface/sync_resource.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/resources/blockwords_sync_resource.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/resources/follow_block_sync_resource.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/resources/follow_sync_resource.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/resources/history_sync_resource.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/resources/settings_sync_resource.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/resources/user_account_cookie_sync_resource.dart';
import 'package:simple_live_app/requests/webdav_client.dart';

class BackupPassphraseRequiredException implements Exception {
  final String message;
  const BackupPassphraseRequiredException(this.message);

  @override
  String toString() => message;
}

class SyncResult {
  final bool uploadedEncrypted;
  final bool fetchedLegacyPlaintext;
  final bool fetchedEncrypted;

  const SyncResult({
    this.uploadedEncrypted = false,
    this.fetchedLegacyPlaintext = false,
    this.fetchedEncrypted = false,
  });
}

class SyncExecutor {
  static final SyncExecutor instance = SyncExecutor._();

  late DAVClient _davClient;
  bool _isSyncAccount = false;
  String _passphrase = '';

  SyncExecutor._();

  List<SyncResource> _resources = [];

  void buildExecutorAttr(
    DAVClient davClient, {
    bool isSyncFollows = true,
    bool isSyncHistories = true,
    bool isSyncBlockWord = true,
    bool isSyncAccount = false,
    bool isSyncSetting = true,
    String passphrase = '',
  }) {
    _davClient = davClient;
    _isSyncAccount = isSyncAccount;
    _passphrase = passphrase;
    _resources = [
      if (isSyncFollows) FollowSyncResource(),
      if (isSyncFollows) FollowBlockSyncResource(),
      if (isSyncHistories) HistorySyncResource(),
      if (isSyncBlockWord) BlockwordsSyncResource(),
      if (isSyncAccount) UserAccountCookieSyncResource(),
      if (isSyncSetting) SettingsSyncResource(),
    ];
  }

  Future<SyncResult> sync(SyncMode mode) async {
    // 绝不向云端写入明文账号 Cookie：开启账号同步且需要上传时必须具备加密口令。
    if (mode != SyncMode.recoveryAll && _isSyncAccount && _passphrase.isEmpty) {
      throw const BackupPassphraseRequiredException('同步平台账号前请先设置备份加密口令');
    }

    final fetchResult = await _doWebDAVFetch();
    final remoteArchive = fetchResult.archive;
    final uploadArchive = Archive();

    for (final resource in _resources) {
      final local = await resource.loadLocal();
      final remote = remoteArchive == null ? null : resource.loadRemote(remoteArchive);

      switch (mode) {
        case SyncMode.uploadAll:
          resource.saveRemote(uploadArchive, local);
          break;

        case SyncMode.recoveryAll:
          if (remote != null) {
            await resource.saveLocal(remote);
          }
          break;

        case SyncMode.bidirectional:
          final merged = remote == null ? local : resource.merge(local, remote);
          await resource.saveLocal(merged);
          resource.saveRemote(uploadArchive, merged);
          break;
      }
    }

    var uploadedEncrypted = false;
    if (mode != SyncMode.recoveryAll) {
      final zipBytes = Uint8List.fromList(ZipEncoder().encode(uploadArchive));
      final bool res;
      if (_passphrase.isNotEmpty) {
        final encryptedBytes = await BackupCrypto.encrypt(zipBytes, _passphrase);
        res = await _davClient.backupEncrypted(encryptedBytes);
        uploadedEncrypted = res;
      } else {
        res = await _davClient.backup(zipBytes);
      }
      if (res) {
        SmartDialog.showToast('上传成功');
      } else {
        SmartDialog.showToast('上传失败');
      }
    }

    return SyncResult(
      uploadedEncrypted: uploadedEncrypted,
      fetchedLegacyPlaintext: fetchResult.isLegacyPlaintext,
      fetchedEncrypted: fetchResult.isEncrypted,
    );
  }

  bool _isNotFoundError(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('404') || msg.contains('not found');
  }

  Future<_FetchOutcome> _doWebDAVFetch() async {
    // 1. 优先拉取加密备份
    var encryptedMissing = false;
    try {
      final encryptedData = await _davClient.recoveryEncrypted();
      if (!BackupCrypto.isEncryptedEnvelope(encryptedData)) {
        throw const BackupCryptoException('云端加密备份文件格式无效或已损坏');
      }
      if (_passphrase.isEmpty) {
        throw const BackupPassphraseRequiredException('检测到云端加密备份，请输入备份加密口令');
      }
      final zipBytes = await BackupCrypto.decrypt(
        Uint8List.fromList(encryptedData),
        _passphrase,
      );
      final archive = await Isolate.run<Archive>(() => ZipDecoder().decodeBytes(zipBytes));
      return _FetchOutcome(archive: archive, isEncrypted: true);
    } on BackupPassphraseRequiredException {
      rethrow;
    } on BackupCryptoException {
      rethrow;
    } catch (e) {
      if (!_isNotFoundError(e)) {
        // 仅在远端确认不存在 golive_backup.enc (404) 时才回退旧版明文备份。
        Log.e("读取加密备份失败: ${LogSanitizer.sanitizeError(e)}", StackTrace.current);
        rethrow;
      }
      encryptedMissing = true;
      Log.d("远端尚无加密备份，尝试兼容旧版备份: ${LogSanitizer.sanitizeError(e)}");
    }

    if (!encryptedMissing) {
      return const _FetchOutcome();
    }

    // 2. 兼容读取旧版明文 backup.zip
    try {
      final legacyData = await _davClient.recovery();
      final archive = await Isolate.run<Archive>(() => ZipDecoder().decodeBytes(legacyData));
      return _FetchOutcome(archive: archive, isLegacyPlaintext: true);
    } catch (e, s) {
      Log.e("WebDAV恢复失败: ${LogSanitizer.sanitizeError(e)}", s);
      return const _FetchOutcome();
    }
  }
}

class _FetchOutcome {
  final Archive? archive;
  final bool isEncrypted;
  final bool isLegacyPlaintext;

  const _FetchOutcome({
    this.archive,
    this.isEncrypted = false,
    this.isLegacyPlaintext = false,
  });
}
