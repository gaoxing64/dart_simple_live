import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/services/proxy/local_socks5_bridge.dart';
import 'package:simple_live_app/services/proxy/proxy_models.dart';

class _MockSocks5Server {
  _MockSocks5Server({
    required this.targetPort,
    this.requireUser,
    this.requirePass,
  });

  final int targetPort;
  final String? requireUser;
  final String? requirePass;

  late ServerSocket _server;
  final List<String> capturedHosts = [];
  final List<int> capturedAtyps = [];

  int get port => _server.port;

  Future<void> start() async {
    _server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen(_handle);
  }

  Future<void> close() async {
    await _server.close();
  }

  Future<void> _handle(Socket client) async {
    Socket? upstream;
    try {
      final reader = _TestReader(client);
      final greet = await reader.readExact(2);
      expect(greet[0], 0x05);
      final methods = await reader.readExact(greet[1]);

      if (requireUser != null) {
        if (!methods.contains(0x02)) {
          client.add(const [0x05, 0xff]);
          await client.flush();
          return;
        }
        client.add(const [0x05, 0x02]);
        await client.flush();

        final authHead = await reader.readExact(2);
        expect(authHead[0], 0x01);
        final uBytes = await reader.readExact(authHead[1]);
        final pLen = (await reader.readExact(1))[0];
        final pBytes = await reader.readExact(pLen);
        final ok = utf8.decode(uBytes) == requireUser && utf8.decode(pBytes) == (requirePass ?? '');
        client.add([0x01, ok ? 0x00 : 0x01]);
        await client.flush();
        if (!ok) {
          return;
        }
      } else {
        client.add(const [0x05, 0x00]);
        await client.flush();
      }

      final reqHead = await reader.readExact(4);
      expect(reqHead[0], 0x05);
      expect(reqHead[1], 0x01); // CONNECT
      final atyp = reqHead[3];
      capturedAtyps.add(atyp);
      String host;
      if (atyp == 0x03) {
        final len = (await reader.readExact(1))[0];
        host = utf8.decode(await reader.readExact(len));
      } else if (atyp == 0x01) {
        final ip = await reader.readExact(4);
        host = ip.join('.');
      } else {
        throw StateError('Unexpected ATYP $atyp');
      }
      await reader.readExact(2); // port
      capturedHosts.add(host);

      upstream = await Socket.connect(InternetAddress.loopbackIPv4, targetPort);
      client.add(const [0x05, 0x00, 0x00, 0x01, 0, 0, 0, 0, 0, 0]);
      await client.flush();

      final leftover = reader.takeRest();
      if (leftover.isNotEmpty) {
        upstream.add(leftover);
      }

      final stream = reader.detach();
      await Future.any([
        stream.listen((d) => upstream!.add(d)).asFuture<void>(),
        upstream.listen((d) => client.add(d)).asFuture<void>(),
      ]);
    } catch (_) {
    } finally {
      upstream?.destroy();
      client.destroy();
    }
  }
}

class _TestReader {
  _TestReader(Socket socket) {
    _sub = socket.listen(
      (data) {
        if (_handed) {
          _controller.add(data);
        } else {
          _buf.add(data);
          _wake();
        }
      },
      onDone: () {
        if (_handed) {
          _controller.close();
        } else {
          _done = true;
          _wake();
        }
      },
    );
  }

  late StreamSubscription<Uint8List> _sub;
  final StreamController<Uint8List> _controller = StreamController<Uint8List>();
  final BytesBuilder _buf = BytesBuilder(copy: false);
  Completer<void>? _waiter;
  bool _done = false;
  bool _handed = false;

  void _wake() {
    final w = _waiter;
    _waiter = null;
    if (w != null && !w.isCompleted) {
      w.complete();
    }
  }

  Future<Uint8List> readExact(int count) async {
    while (true) {
      final bytes = _buf.takeBytes();
      if (bytes.length >= count) {
        final out = Uint8List.fromList(Uint8List.sublistView(bytes, 0, count));
        if (bytes.length > count) {
          _buf.add(Uint8List.sublistView(bytes, count));
        }
        return out;
      }
      if (bytes.isNotEmpty) {
        _buf.add(bytes);
      }
      if (_done) {
        throw StateError('EOF');
      }
      final w = _waiter = Completer<void>();
      await w.future;
    }
  }

  Uint8List takeRest() => _buf.takeBytes();

  Stream<Uint8List> detach() {
    _handed = true;
    if (_done) {
      _controller.close();
    }
    return _controller.stream;
  }

  Future<void> dispose() => _sub.cancel();
}

void main() {
  test('bridge enforces 407 auth, forwards plain HTTP and CONNECT with remote DNS (ATYP=0x03)', () async {
    final targetServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    targetServer.listen((req) async {
      req.response.write('hello:${req.uri.path}');
      await req.response.close();
    });

    final socks = _MockSocks5Server(
      targetPort: targetServer.port,
      requireUser: 'u1',
      requirePass: 'p1',
    );
    await socks.start();

    final bridge = LocalHttpToSocks5Bridge(
      upstream: ProxyEndpoint(
        protocol: ProxyProtocol.socks5,
        host: '127.0.0.1',
        port: socks.port,
        username: 'u1',
        password: 'p1',
      ),
    );
    final local = await bridge.start();

    try {
      // 1. 未鉴权请求必须返回 407
      final rawSocket = await Socket.connect('127.0.0.1', local.port);
      rawSocket.write('GET http://example.invalid/test HTTP/1.1\r\nHost: example.invalid\r\n\r\n');
      await rawSocket.flush();
      final unauthResp = await utf8.decodeStream(rawSocket);
      expect(unauthResp, startsWith('HTTP/1.1 407 '));
      rawSocket.destroy();

      // 2. 通过 dart:io HttpClient 经桥接访问公网域名（验证普通 HTTP + 远程 DNS）
      final client = HttpClient();
      client.findProxy = (_) => 'PROXY ${local.host}:${local.port}';
      client.authenticateProxy = (host, port, scheme, realm) async {
        client.addProxyCredentials(
          host,
          port,
          realm ?? '',
          HttpClientBasicCredentials(local.username, local.password),
        );
        return true;
      };
      final request = await client.getUrl(Uri.parse('http://example.invalid/ping'));
      final response = await request.close();
      final body = await utf8.decodeStream(response);
      client.close(force: true);

      expect(response.statusCode, 200);
      expect(body, 'hello:/ping');
      expect(socks.capturedAtyps.first, 0x03);
      expect(socks.capturedHosts.first, 'example.invalid');

      // 3. 验证 CONNECT 隧道透传与远程 DNS
      final authHeader = 'Basic ${base64Encode(utf8.encode('${local.username}:${local.password}'))}';
      final tunnel = await Socket.connect('127.0.0.1', local.port);
      tunnel.write(
        'CONNECT twitch.invalid:443 HTTP/1.1\r\n'
        'Host: twitch.invalid:443\r\n'
        'Proxy-Authorization: $authHeader\r\n\r\n',
      );
      await tunnel.flush();
      final chunks = <int>[];
      final ready = Completer<void>();
      late StreamSubscription<Uint8List> sub;
      sub = tunnel.listen((data) {
        chunks.addAll(data);
        final text = latin1.decode(chunks);
        if (!ready.isCompleted && text.contains('\r\n\r\n')) {
          ready.complete();
        }
      });
      await ready.future.timeout(const Duration(seconds: 5));
      expect(latin1.decode(chunks), startsWith('HTTP/1.1 200 '));
      tunnel.write('GET /tunnel HTTP/1.1\r\nHost: twitch.invalid\r\nConnection: close\r\n\r\n');
      await tunnel.flush();
      final tunnelFull = Completer<String>();
      sub.onData((data) {
        chunks.addAll(data);
        final text = utf8.decode(chunks, allowMalformed: true);
        if (text.contains('hello:/tunnel') && !tunnelFull.isCompleted) {
          tunnelFull.complete(text);
        }
      });
      expect(await tunnelFull.future.timeout(const Duration(seconds: 5)), contains('hello:/tunnel'));
      await sub.cancel();
      tunnel.destroy();
      expect(socks.capturedAtyps.last, 0x03);
      expect(socks.capturedHosts.last, 'twitch.invalid');
    } finally {
      await bridge.stop();
      await socks.close();
      await targetServer.close(force: true);
    }
  });
}
