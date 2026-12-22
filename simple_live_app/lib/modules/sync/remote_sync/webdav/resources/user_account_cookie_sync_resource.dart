import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/event_bus.dart';
import 'package:simple_live_app/models/db/account.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/interface/sync_resource.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/secure_vault_service.dart';

class UserAccountCookieSyncResource implements SyncResource<List<Account>> {
  @override
  String get fileName => "golive_account.json";

  @override
  Future<List<Account>> loadLocal() async {
    final vault = SecureVaultService.maybeInstance;
    return DBService.instance.getAllAccounts().map((account) {
      final credential = vault?.getAccountCredential(account.id) ?? account.credential;
      return account.copyWith(credential: credential);
    }).toList();
  }

  @override
  List<Account>? loadRemote(Archive archive) {
    final file = archive.findFile(fileName);
    if (file == null) return null;
    final jsonData = jsonDecode(utf8.decode(file.content))['data'];
    return (jsonData as List).map((e) => Account.fromJson(e)).toList();
  }

  @override
  Future<void> saveLocal(List<Account> data) async {
    final vault = SecureVaultService.maybeInstance;
    await DBService.instance.accountBox.clear();
    for (final item in data) {
      await vault?.setAccountCredential(item.id, item.credential);
      await DBService.instance.addAccount(item);
    }
    await DBService.instance.accountBox.compact();
    EventBus.instance.emit(Constant.kUpdateAccount, 0);
  }

  @override
  void saveRemote(Archive archive, List<Account> data) {
    final bytes = utf8.encode(jsonEncode({
      'data': data.map((e) => e.toJson()).toList(),
    }));
    archive.addFile(
      ArchiveFile(fileName, bytes.length, bytes),
    );
  }

  @override
  List<Account> merge(List<Account> local, List<Account> remote) {
    final map = {for (final item in local) item.siteId: item};

    for (final account in remote) {
      final localAc = map[account.siteId];
      if (localAc == null || account.updatedAt > localAc.updatedAt) {
        map[account.siteId] = account;
      }
    }
    return map.values.toList();
  }
}
