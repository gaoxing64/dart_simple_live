// 回归测试：触觉反馈的语义配对。
//
// 每条断言都钉在真实调用点所在源码上：导航 / 开关用 selection，成功结果用
// success，无效或受阻操作（权限、认证、锁定的开关）用 warning，失败用 error。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _source(String path) => File(path).readAsStringSync().replaceAll('\r\n', '\n');

void main() {
  group('M3EHaptics 语义配对', () {
    test('导航目的地切换只在目标变化时触发一次 selection', () {
      final source = _source('lib/modules/indexed/indexed_controller.dart');
      final guarded = RegExp(
        r'if \(index\.value != i\) \{\s*M3EHaptics\.selection\(\);\s*\}\s*index\.value = i;',
      );
      expect(
        guarded.hasMatch(source),
        isTrue,
        reason: 'setIndex 应在 index.value != i 时触发一次 selection，再写入 index.value',
      );
    });

    test('设置开关正常切换用 selection，锁定提示用 warning', () {
      final source = _source('lib/widgets/settings/settings_switch.dart');
      expect(
        RegExp(r'M3EHaptics\.selection\(\);\s*onChanged\(next\);').hasMatch(source),
        isTrue,
        reason: '正常切换应保留 selection 反馈',
      );
      expect(
        RegExp(r'void _onLockedTap\(BuildContext context\) \{[\s\S]*?M3EHaptics\.warning\(\);')
            .hasMatch(source),
        isTrue,
        reason: '锁定的开关是受阻操作，应使用 warning',
      );
      expect(
        source.contains('M3EHaptics.light()'),
        isFalse,
        reason: '锁定提示不应再使用 light',
      );
    });

    test('成功结果在 toast 前使用 success', () {
      expect(
        RegExp(r'Utils\.copyToClipboard\(playUrl\.urls\.first\);\s*M3EHaptics\.success\(\);\s*SmartDialog\.showToast\("已复制直链"\);')
            .hasMatch(_source('lib/modules/live_room/live_room_controller.dart')),
        isTrue,
      );
      expect(
        RegExp(r'M3EHaptics\.success\(\);\s*SmartDialog\.showToast\("已保存截图至相册"\);')
            .hasMatch(_source('lib/modules/live_room/player/player_controller.dart')),
        isTrue,
      );
      expect(
        RegExp(r"M3EHaptics\.success\(\);\s*SmartDialog\.showToast\('\$\{site\.name\}登录成功!'\);")
            .hasMatch(_source('lib/modules/mine/account/account_controller.dart')),
        isTrue,
      );
      expect(
        RegExp(r'M3EHaptics\.success\(\);\s*SmartDialog\.showToast\("登录成功！"\);')
            .hasMatch(_source('lib/modules/sync/remote_sync/webdav/remote_sync_webdav_controller.dart')),
        isTrue,
      );
      expect(
        RegExp(r'M3EHaptics\.success\(\);\s*SmartDialog\.showToast\("保存成功"\);')
            .hasMatch(_source('lib/modules/settings/other/other_settings_controller.dart')),
        isTrue,
      );
    });

    test('无效或受阻操作在 toast 前使用 warning', () {
      expect(
        RegExp(r'M3EHaptics\.warning\(\);\s*SmartDialog\.showToast\("无法获取播放链接"\);')
            .hasMatch(_source('lib/modules/live_room/live_room_controller.dart')),
        isTrue,
      );
      expect(
        RegExp(r'M3EHaptics\.warning\(\);\s*SmartDialog\.showToast\("没有相册权限"\);')
            .hasMatch(_source('lib/modules/live_room/player/player_controller.dart')),
        isTrue,
      );
      expect(
        RegExp(r'M3EHaptics\.warning\(\);\s*SmartDialog\.showToast\("WebDAV账号密码验证失败，请重新输入！"\);')
            .hasMatch(_source('lib/modules/sync/remote_sync/webdav/remote_sync_webdav_controller.dart')),
        isTrue,
      );
    });

    test('失败在 toast 前使用 error', () {
      expect(
        RegExp(r'M3EHaptics\.error\(\);\s*SmartDialog\.showToast\("获取直链失败: \$e"\);')
            .hasMatch(_source('lib/modules/live_room/live_room_controller.dart')),
        isTrue,
      );
      expect(
        RegExp(r'M3EHaptics\.error\(\);\s*SmartDialog\.showToast\("截图失败,数据为空"\);')
            .hasMatch(_source('lib/modules/live_room/player/player_controller.dart')),
        isTrue,
      );
      expect(
        RegExp(r'M3EHaptics\.error\(\);\s*SmartDialog\.showToast\("截图失败"\);')
            .hasMatch(_source('lib/modules/live_room/player/player_controller.dart')),
        isTrue,
      );
      expect(
        RegExp(r"M3EHaptics\.error\(\);\s*SmartDialog\.showToast\('\$\{site\.name\}参数认证错误，请重新设置'\);")
            .hasMatch(_source('lib/modules/mine/account/account_controller.dart')),
        isTrue,
      );
      expect(
        RegExp(r'M3EHaptics\.error\(\);\s*SmartDialog\.showToast\("保存失败:\$e"\);')
            .hasMatch(_source('lib/modules/settings/other/other_settings_controller.dart')),
        isTrue,
      );
    });
  });
}
