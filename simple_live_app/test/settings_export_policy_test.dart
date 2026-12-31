import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/services/settings_export_policy.dart';

void main() {
  group('SettingsExportPolicy', () {
    test('excludes sensitive, telemetry, and device-local keys on export', () {
      final exported = SettingsExportPolicy.filterForExport({
        LocalStorageService.kThemeMode: 1,
        LocalStorageService.kDanmuSize: 18.0,
        LocalStorageService.kBilibiliCookie: 'SESSDATA=leak',
        LocalStorageService.kDouyinCookie: 'sessionid=leak',
        LocalStorageService.kDouyuCookie: 'acf_auth=leak',
        LocalStorageService.kDouyuDyDid: 'did',
        LocalStorageService.kDouyuLTP0: 'ltp0',
        LocalStorageService.kWebDAVUri: 'https://dav.example.com',
        LocalStorageService.kWebDAVUser: 'alice',
        LocalStorageService.kWebDAVPassword: 'secret',
        LocalStorageService.kLogEnable: true,
        LocalStorageService.kFirebaseEnable: true,
        LocalStorageService.kHiveDbVer: 20002,
        'UnknownInjectedKey': 'evil',
      });

      expect(
          exported.keys,
          unorderedEquals([
            LocalStorageService.kThemeMode,
            LocalStorageService.kDanmuSize,
          ]));
    });

    test('filters unauthorized and non-json values on import', () {
      final imported = SettingsExportPolicy.filterForImport({
        LocalStorageService.kThemeMode: 2,
        LocalStorageService.kWebDAVPassword: 'injected-password',
        LocalStorageService.kLogEnable: true,
        LocalStorageService.kDanmuSize: Object(),
        'arbitraryKey': 'nope',
      });

      expect(imported, {LocalStorageService.kThemeMode: 2});
    });
  });
}
