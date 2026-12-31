import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/services/stream_relay/stream_relay_service.dart';

void main() {
  test('StreamRelayService strips cookie and authorization across cross-host redirect', () async {
    String? seenCookie;
    String? seenAuth;
    String? seenCustom;

    final targetServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => targetServer.close(force: true));
    targetServer.listen((req) async {
      seenCookie = req.headers.value('cookie');
      seenAuth = req.headers.value('authorization');
      seenCustom = req.headers.value('referer');
      req.response.statusCode = HttpStatus.ok;
      req.response.add(Uint8List.fromList([0x46, 0x4c, 0x56, 0x01]));
      await req.response.close();
    });

    final originServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => originServer.close(force: true));
    originServer.listen((req) async {
      req.response.statusCode = HttpStatus.found;
      req.response.headers.set(
        HttpHeaders.locationHeader,
        'http://127.0.0.1:${targetServer.port}/final.flv',
      );
      await req.response.close();
    });

    final relay = StreamRelayService();
    addTearDown(relay.onClose);

    final relayedUrl = await relay.register(
      url: 'http://127.0.0.1:${originServer.port}/start.flv',
      headers: const {
        'Cookie': 'SESSDATA=secret',
        'Authorization': 'Bearer tok',
        'Referer': 'https://example.com',
      },
    );

    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    final resp = await (await client.getUrl(Uri.parse(relayedUrl))).close();
    final body = await resp.fold<List<int>>([], (acc, chunk) => acc..addAll(chunk));

    expect(resp.statusCode, HttpStatus.ok);
    expect(body, [0x46, 0x4c, 0x56, 0x01]);
    expect(seenCookie, isNull);
    expect(seenAuth, isNull);
    expect(seenCustom, 'https://example.com');
  });
}
