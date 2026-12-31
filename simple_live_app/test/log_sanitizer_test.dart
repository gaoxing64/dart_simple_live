import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';

void main() {
  group('LogSanitizer', () {
    test('redacts sensitive request and response headers case-insensitively', () {
      final redacted = LogSanitizer.redactHeaders({
        'Cookie': 'SESSDATA=secret123; bili_jct=abc',
        'Set-Cookie': ['LTP0=token; HttpOnly'],
        'Authorization': 'Basic dXNlcjpwYXNz',
        'X-Golive-Sync-Token': 'deadbeef',
        'Content-Type': 'application/json',
      });

      expect(redacted['Cookie'], LogSanitizer.redacted);
      expect(redacted['Set-Cookie'], LogSanitizer.redacted);
      expect(redacted['Authorization'], LogSanitizer.redacted);
      expect(redacted['X-Golive-Sync-Token'], LogSanitizer.redacted);
      expect(redacted['Content-Type'], 'application/json');
    });

    test('redacts url userinfo, relay token, and sensitive query params', () {
      const raw = 'https://alice:hunter2@example.com/live/stream?wsSecret=abc123&acfun.api.visitor_st=tok&room=42';
      final safe = LogSanitizer.redactUrl(raw);
      expect(safe, isNot(contains('hunter2')));
      expect(safe, isNot(contains('abc123')));
      expect(safe, isNot(contains('tok')));
      expect(safe, contains('room=42'));

      const relayUrl = 'http://127.0.0.1:45678/s/550e8400-e29b-41d4-a716-446655440000.flv';
      final safeRelay = LogSanitizer.redactUrl(relayUrl);
      expect(safe, isNot(contains('550e8400-e29b-41d4-a716-446655440000')));
      expect(safeRelay, isNot(contains('550e8400-e29b-41d4-a716-446655440000')));
    });

    test('recursively redacts json objects and stringified json', () {
      final redacted = LogSanitizer.redactJsonValue({
        'siteId': 'bilibili',
        'credential': '{"cookie":"SESSDATA=xyz","LTP0":"p0"}',
        'nested': {
          'password': 'my-webdav-password',
          'ok': true,
        },
      }) as Map<String, dynamic>;

      expect(redacted['siteId'], 'bilibili');
      expect(redacted['credential'], LogSanitizer.redacted);
      expect((redacted['nested'] as Map)['password'], LogSanitizer.redacted);
      expect((redacted['nested'] as Map)['ok'], isTrue);
    });

    test('redacts plaintext cookies and relay tokens inside arbitrary text', () {
      const raw = 'Account error SESSDATA=secret_sess; bili_jct=secret_jct; '
          'url=http://127.0.0.1:9999/s/12345678-1234-1234-1234-1234567890ab.flv '
          'Cookie: sid=foo\n{"password":"pw123"}';
      final safe = LogSanitizer.redactText(raw);
      expect(safe, isNot(contains('secret_sess')));
      expect(safe, isNot(contains('secret_jct')));
      expect(safe, isNot(contains('12345678-1234-1234-1234-1234567890ab')));
      expect(safe, isNot(contains('sid=foo')));
      expect(safe, isNot(contains('pw123')));
    });

    test('shortTag returns deterministic non-plaintext tag', () {
      const token = '550e8400-e29b-41d4-a716-446655440000';
      final tag = LogSanitizer.shortTag(token);
      expect(tag.length, 8);
      expect(tag, LogSanitizer.shortTag(token));
      expect(token, isNot(contains(tag)));
    });
  });
}
