import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/modules/live_room/player/player_controller.dart';
import 'package:simple_live_app/services/proxy/proxy_models.dart';
import 'package:simple_live_app/services/proxy/system_proxy_detector.dart';

void main() {
  group('ProxyMode & ProxyEndpoint', () {
    test('defaults to follow system proxy', () {
      expect(ProxyMode.fromStorage(null), ProxyMode.system);
      expect(ProxyMode.fromStorage(99), ProxyMode.system);
      expect(ProxyMode.fromStorage(0), ProxyMode.off);
      expect(ProxyMode.fromStorage(1), ProxyMode.system);
      expect(ProxyMode.fromStorage(2), ProxyMode.custom);
    });

    test('parses HTTP, SOCKS5, IPv6 and credentials safely', () {
      final parsed = ProxyEndpoint.tryParse('socks5://alice:p%40ss%3A1@127.0.0.1:1080');
      expect(parsed, isNotNull);
      expect(parsed!.protocol, ProxyProtocol.socks5);
      expect(parsed.host, '127.0.0.1');
      expect(parsed.port, 1080);
      expect(parsed.username, 'alice');
      expect(parsed.password, 'p@ss:1');
      expect(parsed.displayLabel, 'socks5://alice@127.0.0.1:1080');
      expect(parsed.displayLabel.contains('p@ss'), isFalse);
      expect(parsed.toString().contains('p@ss'), isFalse);

      final ipv6 = ProxyEndpoint.tryParse('http://[::1]:7897');
      expect(ipv6, isNotNull);
      expect(ipv6!.host, '::1');
      expect(ipv6.port, 7897);
      expect(ipv6.toUriString(), 'http://[::1]:7897');

      final bare = ProxyEndpoint.tryParse('127.0.0.1:7890');
      expect(bare, isNotNull);
      expect(bare!.protocol, ProxyProtocol.http);
      expect(bare.port, 7890);

      expect(ProxyEndpoint.tryParse('ftp://127.0.0.1:21'), isNull);
      expect(ProxyEndpoint.tryParse('127.0.0.1:99999'), isNull);
    });
  });

  group('ProxyRoutingPolicy', () {
    test('always bypasses loopback, private LAN and link-local hosts', () {
      for (final host in [
        'localhost',
        'sub.localhost',
        '127.0.0.1',
        '127.4.5.6',
        '::1',
        '[::1]',
        '10.0.0.1',
        '172.16.0.1',
        '172.31.255.254',
        '192.168.1.10',
        '169.254.1.2',
        '100.64.0.1',
        'fc00::1',
        'fd00::1',
        'fe80::1',
        'nas.local',
        '::ffff:127.0.0.1',
        '::ffff:192.168.1.1',
      ]) {
        expect(ProxyRoutingPolicy.isAlwaysDirectHost(host), isTrue, reason: '$host must bypass');
      }

      for (final host in [
        'gql.twitch.tv',
        'irc-ws.chat.twitch.tv',
        'static-cdn.jtvnw.net',
        'live.bilibili.com',
        '1.1.1.1',
        '172.15.255.255',
        '172.32.0.1',
      ]) {
        expect(ProxyRoutingPolicy.isAlwaysDirectHost(host), isFalse, reason: '$host should proxy');
      }
    });

    test('supports wildcard, suffix, local and IP prefix bypass patterns', () {
      expect(ProxyRoutingPolicy.matchesHostPattern('sub.example.com', '*.example.com'), isTrue);
      expect(ProxyRoutingPolicy.matchesHostPattern('example.com', '*.example.com'), isTrue);
      expect(ProxyRoutingPolicy.matchesHostPattern('sub.example.com', '.example.com'), isTrue);
      expect(ProxyRoutingPolicy.matchesHostPattern('notexample.com', '*.example.com'), isFalse);
      expect(ProxyRoutingPolicy.matchesHostPattern('intranet', '<local>'), isTrue);
      expect(ProxyRoutingPolicy.matchesHostPattern('gql.twitch.tv', '<local>'), isFalse);
      expect(ProxyRoutingPolicy.matchesHostPattern('192.168.12.34', '192.168.*'), isTrue);
      expect(ProxyRoutingPolicy.matchesHostPattern('api.bilibili.com', '*.bilibili.com:443'), isTrue);
      expect(ProxyRoutingPolicy.matchesHostPattern('www.bilibili.com', 'bilibili.com'), isFalse);
    });

    test('routes all non-bypassed hosts through proxy without overseas domain list', () {
      final bypass = ProxyRoutingPolicy.parseBypassList('*.internal.test; 10.20.*\nfoo.bar');
      expect(bypass, ['*.internal.test', '10.20.*', 'foo.bar']);

      expect(ProxyRoutingPolicy.shouldProxyUri(Uri.parse('https://gql.twitch.tv/gql'), bypassHosts: bypass), isTrue);
      expect(ProxyRoutingPolicy.shouldProxyUri(Uri.parse('https://live.bilibili.com/'), bypassHosts: bypass), isTrue);
      expect(ProxyRoutingPolicy.shouldProxyUri(Uri.parse('http://127.0.0.1:45678/s/abc.flv'), bypassHosts: bypass),
          isFalse);
      expect(
          ProxyRoutingPolicy.shouldProxyUri(Uri.parse('http://192.168.1.50:23234/sync'), bypassHosts: bypass), isFalse);
      expect(
          ProxyRoutingPolicy.shouldProxyUri(Uri.parse('https://api.internal.test/v1'), bypassHosts: bypass), isFalse);
    });
  });

  group('SystemProxyDetector parsers', () {
    test('parses Windows single address, per-scheme, override and PAC-only configs', () {
      final single = SystemProxyDetector.parseWindowsProxySettings(
        proxyEnable: true,
        proxyServer: '127.0.0.1:7897',
        proxyOverride: 'localhost;127.*;<local>',
      );
      expect(single.endpoint?.protocol, ProxyProtocol.http);
      expect(single.endpoint?.host, '127.0.0.1');
      expect(single.endpoint?.port, 7897);
      expect(single.bypassHosts, ['localhost', '127.*', '<local>']);

      final multi = SystemProxyDetector.parseWindowsProxySettings(
        proxyEnable: true,
        proxyServer: 'http=127.0.0.1:7890;https=127.0.0.1:7897;socks=127.0.0.1:7898',
      );
      expect(multi.endpoint?.protocol, ProxyProtocol.http);
      expect(multi.endpoint?.port, 7897);

      final socksOnly = SystemProxyDetector.parseWindowsProxySettings(
        proxyEnable: true,
        proxyServer: 'socks=127.0.0.1:10808',
      );
      expect(socksOnly.endpoint?.protocol, ProxyProtocol.socks5);
      expect(socksOnly.endpoint?.port, 10808);

      final pacOnly = SystemProxyDetector.parseWindowsProxySettings(
        proxyEnable: false,
        autoConfigUrl: 'http://127.0.0.1:8080/proxy.pac',
      );
      expect(pacOnly.hasPacOnly, isTrue);
      expect(pacOnly.pacUrl, 'http://127.0.0.1:8080/proxy.pac');
    });

    test('parses native platform channel map and environment variables', () {
      final native = SystemProxyDetector.parseNativeProxyMap(
        {
          'httpHost': '127.0.0.1',
          'httpPort': 7890,
          'bypass': ['*.local', '10.*'],
        },
        source: 'android',
      );
      expect(native.endpoint?.displayLabel, 'http://127.0.0.1:7890');
      expect(native.bypassHosts, ['*.local', '10.*']);

      final env = SystemProxyDetector.detectFromEnvironment({
        'HTTPS_PROXY': 'http://127.0.0.1:7897',
        'NO_PROXY': 'localhost,127.0.0.1',
      });
      expect(env.endpoint?.port, 7897);
      expect(env.bypassHosts, ['localhost', '127.0.0.1']);
    });
  });

  group('Player proxy properties', () {
    test('explicitly clears http-proxy when direct or relay URL', () {
      expect(buildPlayerProxyProperties(proxyUrl: null), {'http-proxy': ''});
      expect(buildPlayerProxyProperties(proxyUrl: ''), {'http-proxy': ''});
      expect(buildPlayerProxyProperties(proxyUrl: 'http://127.0.0.1:7897'), {
        'http-proxy': 'http://127.0.0.1:7897',
      });
    });
  });
}
