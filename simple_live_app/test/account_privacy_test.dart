import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/models/db/account.dart';
import 'package:simple_live_app/services/local_storage_service.dart';

void main() {
  group('Account and LocalStorage privacy', () {
    test('Account.toString masks credential when populated', () {
      final account = Account(
        id: '0',
        siteId: 'bilibili',
        userName: 'demo',
        credential: '{"cookie":"SESSDATA=top-secret-value"}',
        createdAt: 1,
        updatedAt: 2,
      );
      final text = account.toString();
      expect(text, isNot(contains('top-secret-value')));
      expect(text, isNot(contains('SESSDATA')));
      expect(text, contains('credential: [REDACTED]'));
    });

    test('Account.toString marks empty credential clearly', () {
      final account = Account(
        id: '1',
        siteId: 'douyu',
        credential: '',
        createdAt: 1,
        updatedAt: 2,
      );
      expect(account.toString(), contains('credential: [EMPTY]'));
    });

    test('LocalStorageService flags all legacy cookie and WebDAV keys as sensitive', () {
      for (final key in [
        LocalStorageService.kBilibiliCookie,
        LocalStorageService.kDouyinCookie,
        LocalStorageService.kDouyuCookie,
        LocalStorageService.kDouyuDyDid,
        LocalStorageService.kDouyuLTP0,
        LocalStorageService.kWebDAVUri,
        LocalStorageService.kWebDAVUser,
        LocalStorageService.kWebDAVPassword,
      ]) {
        expect(LocalStorageService.isSensitiveKey(key), isTrue, reason: key);
      }
      expect(LocalStorageService.isSensitiveKey(LocalStorageService.kThemeMode), isFalse);
    });
  });
}
