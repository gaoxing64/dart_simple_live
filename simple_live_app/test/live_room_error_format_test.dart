import 'package:flutter_test/flutter_test.dart';
import 'package:livecore/livecore.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';

void main() {
  tearDown(() {
    Log.debugLogs.clear();
  });

  group('Log.formatError', () {
    test('展开 statusCode 为 0 的 CoreError 消息', () {
      const err = CoreError(
        message: '解析 Twitch GQL 响应失败: invalid type: null, expected a string',
        statusCode: 0,
      );
      expect(
        Log.formatError(err),
        '解析 Twitch GQL 响应失败: invalid type: null, expected a string',
      );
      expect(Log.formatError(err), isNot(contains("Instance of 'CoreError'")));
    });

    test('展开非零 statusCode 的 CoreError 并保留错误码', () {
      const err = CoreError(message: '服务器找不到请求的资源(404)', statusCode: 404);
      expect(Log.formatError(err), 'CoreError(404): 服务器找不到请求的资源(404)');
    });

    test('普通 Exception 与 Error 保持原样字符串，null 返回空串', () {
      expect(Log.formatError(null), '');
      expect(Log.formatError(StateError('boom')), 'Bad state: boom');
      expect(Log.formatError(Exception('oops')), 'Exception: oops');
    });

    test('配合 LogSanitizer 脱敏敏感查询参数', () {
      const err = CoreError(
        message: '请求失败: https://usher.ttvnw.net/a.m3u8?token=secret123&sig=abc',
        statusCode: 403,
      );
      final formatted = LogSanitizer.redactText(Log.formatError(err));
      expect(formatted, contains('CoreError(403):'));
      expect(formatted, isNot(contains('secret123')));
      expect(formatted, contains('REDACTED'));
    });
  });

  group('Log.logPrint', () {
    test('记录 CoreError 时展开详细消息而不是 Instance of CoreError', () {
      const err = CoreError(message: 'Could not find user: missing_id', statusCode: 0);
      Log.logPrint(err, false);
      expect(Log.debugLogs, hasLength(1));
      expect(Log.debugLogs.first.content, 'Could not find user: missing_id');
      expect(Log.debugLogs.first.content, isNot(contains("Instance of 'CoreError'")));
    });
  });
}
