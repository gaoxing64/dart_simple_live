import 'dart:async';
import 'dart:typed_data';

import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';
import 'package:webdav_client/webdav_client.dart';

class DAVClient {
  late Client client;
  Completer<bool> pingCompleter = Completer();
  String root = "/golive_app";

  static bool isHttpsUri(String rawUri) {
    final parsed = Uri.tryParse(rawUri.trim());
    return parsed != null && parsed.scheme.toLowerCase() == 'https';
  }

  DAVClient(
    String webDAVUri,
    String webDAVUser,
    String webDAVPassword, {
    String webDAVDirectory = "/golive_app",
  }) {
    client = newClient(
      webDAVUri,
      user: webDAVUser,
      password: webDAVPassword,
    );
    client.setHeaders(
      {
        'accept-charset': 'utf-8',
        'Content-Type': 'text/xml',
      },
    );
    client.setConnectTimeout(8000);
    client.setSendTimeout(8000);
    client.setReceiveTimeout(8000);
    pingCompleter.complete(_ping());
    root = webDAVDirectory;
  }

  Future<bool> _ping() async {
    try {
      await client.ping();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 旧版明文 ZIP 路径（仅用于兼容恢复及无账号同步）。
  String get backupFile => "$root/backup.zip";

  /// 新版端到端加密信封路径（AES-256-GCM）。
  String get encryptedBackupFile => "$root/golive_backup.enc";

  Future<bool> backup(Uint8List data) => _writeRemote(backupFile, data);

  Future<bool> backupEncrypted(Uint8List data) => _writeRemote(encryptedBackupFile, data);

  Future<bool> _writeRemote(String path, Uint8List data) async {
    try {
      await client.mkdir(root);
      await client.write(path, data);
    } catch (e, s) {
      Log.e("WebDAV上传失败: ${LogSanitizer.sanitizeError(e)}", s);
      return false;
    }
    return true;
  }

  Future<List<int>> recovery() async {
    await client.mkdir(root);
    return await client.read(backupFile);
  }

  Future<List<int>> recoveryEncrypted() async {
    await client.mkdir(root);
    return await client.read(encryptedBackupFile);
  }

  Future<bool> deleteLegacyBackup() async {
    try {
      await client.remove(backupFile);
      return true;
    } catch (e) {
      Log.w("删除旧版明文备份失败: ${LogSanitizer.sanitizeError(e)}");
      return false;
    }
  }
}
