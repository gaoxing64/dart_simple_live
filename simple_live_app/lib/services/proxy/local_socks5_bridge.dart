import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:simple_live_app/services/proxy/proxy_models.dart';

/// 纯 Dart 本地回环 HTTP → SOCKS5 桥接器。
///
/// 仅在上游为 SOCKS5 时懒启动：
/// - 严格绑定 `127.0.0.1:0`，每会话生成 128-bit 随机密码校验 `Proxy-Authorization`；
/// - 支持 `CONNECT` 隧道（HTTPS / WSS）与普通 HTTP 转发；
/// - 上游遵循 RFC 1928 / RFC 1929，域名以 `ATYP=0x03 (DOMAINNAME)` 透传，实现远程 DNS；
/// - 关闭或切换模式时立即释放监听端口与所有活跃连接。
class LocalHttpToSocks5Bridge {
  LocalHttpToSocks5Bridge({
    required this.upstream,
    this.connectTimeout = const Duration(seconds: 15),
  })  : _username = 'golive',
        _password = _generateToken();

  final ProxyEndpoint upstream;
  final Duration connectTimeout;
  final String _username;
  final String _password;

  ServerSocket? _server;
  StreamSubscription<Socket>? _acceptSub;
  final Set<Socket> _activeSockets = <Socket>{};
  bool _closed = false;

  static const int _maxHeaderBytes = 64 * 1024;

  bool get isRunning => _server != null && !_closed;

  int? get port => _server?.port;

  ProxyEndpoint? get localEndpoint {
    final p = port;
    if (p == null) {
      return null;
    }
    return ProxyEndpoint(
      protocol: ProxyProtocol.http,
      host: '127.0.0.1',
      port: p,
      username: _username,
      password: _password,
    );
  }

  String? get localProxyUriString => localEndpoint?.toUriString();

  Future<ProxyEndpoint> start() async {
    if (_closed) {
      throw StateError('LocalHttpToSocks5Bridge already closed');
    }
    if (_server != null) {
      return localEndpoint!;
    }
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    _acceptSub = server.listen(
      (socket) => unawaited(_handleClient(socket)),
      onError: (_) {},
    );
    return localEndpoint!;
  }

  Future<void> stop() async {
    _closed = true;
    final sub = _acceptSub;
    _acceptSub = null;
    await sub?.cancel();
    final server = _server;
    _server = null;
    await server?.close();
    final sockets = _activeSockets.toList(growable: false);
    _activeSockets.clear();
    for (final socket in sockets) {
      socket.destroy();
    }
  }

  Future<void> _handleClient(Socket client) async {
    _activeSockets.add(client);
    Socket? remote;
    try {
      client.setOption(SocketOption.tcpNoDelay, true);
      final reader = _SocketReader(client);
      final headerData = await reader.readUntilHeadersEnd(
        maxBytes: _maxHeaderBytes,
        timeout: connectTimeout,
      );
      if (headerData == null) {
        return;
      }

      final headerText = latin1.decode(headerData.bytes);
      final lines = headerText.split('\r\n');
      if (lines.isEmpty || lines.first.trim().isEmpty) {
        await _sendSimpleResponse(client, 400, 'Bad Request');
        return;
      }

      final requestLineParts = lines.first.split(' ');
      if (requestLineParts.length < 3) {
        await _sendSimpleResponse(client, 400, 'Bad Request');
        return;
      }
      final method = requestLineParts[0].toUpperCase();
      final target = requestLineParts[1];
      final version = requestLineParts[2];

      final headers = <String, String>{};
      final rawHeaders = <(String, String)>[];
      for (var i = 1; i < lines.length; i++) {
        final line = lines[i];
        if (line.isEmpty) {
          continue;
        }
        final colon = line.indexOf(':');
        if (colon <= 0) {
          continue;
        }
        final name = line.substring(0, colon).trim();
        final value = line.substring(colon + 1).trim();
        headers[name.toLowerCase()] = value;
        rawHeaders.add((name, value));
      }

      if (!_isAuthorized(headers['proxy-authorization'])) {
        await _sendAuthRequired(client);
        return;
      }

      if (method == 'CONNECT') {
        final parsed = _splitHostPort(target);
        if (parsed == null) {
          await _sendSimpleResponse(client, 400, 'Bad Request');
          return;
        }
        final tunnel = await _openSocks5Tunnel(parsed.$1, parsed.$2);
        remote = tunnel.$1;
        _activeSockets.add(remote);
        client.add(latin1.encode('HTTP/1.1 200 Connection Established\r\n\r\n'));
        await client.flush();
        await _relayBidirectional(
          client: client,
          clientReader: reader,
          remote: remote,
          remoteReader: tunnel.$2,
        );
        return;
      }

      final uri = Uri.tryParse(target);
      if (uri == null || uri.host.isEmpty || (uri.scheme != 'http' && uri.scheme != 'https')) {
        await _sendSimpleResponse(client, 400, 'Bad Request');
        return;
      }
      final targetPort = uri.hasPort ? uri.port : (uri.scheme == 'https' ? 443 : 80);
      final tunnel = await _openSocks5Tunnel(uri.host, targetPort);
      remote = tunnel.$1;
      _activeSockets.add(remote);

      final originPath = StringBuffer(uri.path.isEmpty ? '/' : uri.path);
      if (uri.hasQuery) {
        originPath
          ..write('?')
          ..write(uri.query);
      }
      final rewritten = StringBuffer('$method $originPath $version\r\n');
      for (final (name, value) in rawHeaders) {
        final lower = name.toLowerCase();
        if (lower == 'proxy-authorization' || lower == 'proxy-connection' || lower == 'connection') {
          continue;
        }
        rewritten.write('$name: $value\r\n');
      }
      // 桥接按单请求转发，显式声明 Connection: close 避免复用连接上的后续绝对 URI 直达源站
      rewritten.write('Connection: close\r\n\r\n');
      remote.add(latin1.encode(rewritten.toString()));
      await remote.flush();

      await _relayBidirectional(
        client: client,
        clientReader: reader,
        remote: remote,
        remoteReader: tunnel.$2,
      );
    } on _Socks5Exception catch (e) {
      await _safeSendError(client, e.httpStatus, e.reasonPhrase);
    } on TimeoutException {
      await _safeSendError(client, 504, 'Gateway Timeout');
    } catch (_) {
      await _safeSendError(client, 502, 'Bad Gateway');
    } finally {
      _activeSockets.remove(client);
      if (remote != null) {
        _activeSockets.remove(remote);
        remote.destroy();
      }
      client.destroy();
    }
  }

  Future<(Socket, _SocketReader)> _openSocks5Tunnel(String targetHost, int targetPort) async {
    final upstreamHost = upstream.host.trim().replaceAll('[', '').replaceAll(']', '');
    final socket = await Socket.connect(
      upstreamHost,
      upstream.port,
      timeout: connectTimeout,
    );
    socket.setOption(SocketOption.tcpNoDelay, true);
    try {
      final reader = _SocketReader(socket);
      final hasAuth = upstream.hasAuth;
      // 握手：若上游配置了账密，同时声明无认证与账密认证方法供服务端选择
      if (hasAuth) {
        socket.add(const [0x05, 0x02, 0x00, 0x02]);
      } else {
        socket.add(const [0x05, 0x01, 0x00]);
      }
      await socket.flush();

      final methodReply = await reader.readExact(2, timeout: connectTimeout);
      if (methodReply[0] != 0x05) {
        throw const _Socks5Exception(502, 'Invalid SOCKS5 Version');
      }
      final selectedMethod = methodReply[1];
      if (selectedMethod == 0x02) {
        if (!hasAuth) {
          throw const _Socks5Exception(502, 'SOCKS5 Auth Required');
        }
        final userBytes = utf8.encode(upstream.username);
        final passBytes = utf8.encode(upstream.password);
        if (userBytes.length > 255 || passBytes.length > 255) {
          throw const _Socks5Exception(502, 'SOCKS5 Credentials Too Long');
        }
        final authReq = BytesBuilder(copy: false)
          ..addByte(0x01)
          ..addByte(userBytes.length)
          ..add(userBytes)
          ..addByte(passBytes.length)
          ..add(passBytes);
        socket.add(authReq.takeBytes());
        await socket.flush();

        final authReply = await reader.readExact(2, timeout: connectTimeout);
        if (authReply[0] != 0x01 || authReply[1] != 0x00) {
          throw const _Socks5Exception(502, 'SOCKS5 Auth Failed');
        }
      } else if (selectedMethod != 0x00) {
        throw const _Socks5Exception(502, 'SOCKS5 Method Unsupported');
      }

      final connectReq = _buildSocks5ConnectRequest(targetHost, targetPort);
      socket.add(connectReq);
      await socket.flush();

      final head = await reader.readExact(4, timeout: connectTimeout);
      if (head[0] != 0x05) {
        throw const _Socks5Exception(502, 'Invalid SOCKS5 Reply');
      }
      if (head[1] != 0x00) {
        throw const _Socks5Exception(502, 'SOCKS5 Connect Failed');
      }
      final atyp = head[3];
      switch (atyp) {
        case 0x01:
          await reader.readExact(4 + 2, timeout: connectTimeout);
          break;
        case 0x04:
          await reader.readExact(16 + 2, timeout: connectTimeout);
          break;
        case 0x03:
          final len = (await reader.readExact(1, timeout: connectTimeout))[0];
          await reader.readExact(len + 2, timeout: connectTimeout);
          break;
        default:
          throw const _Socks5Exception(502, 'Invalid SOCKS5 ATYP');
      }

      return (socket, reader);
    } catch (_) {
      socket.destroy();
      rethrow;
    }
  }

  Uint8List _buildSocks5ConnectRequest(String rawHost, int port) {
    final bare = rawHost.trim().replaceAll('[', '').replaceAll(']', '');
    final builder = BytesBuilder(copy: false)
      ..addByte(0x05) // VER
      ..addByte(0x01) // CMD = CONNECT
      ..addByte(0x00); // RSV

    final parsedIp = InternetAddress.tryParse(bare);
    if (parsedIp != null && parsedIp.type == InternetAddressType.IPv4) {
      builder
        ..addByte(0x01)
        ..add(parsedIp.rawAddress);
    } else if (parsedIp != null && parsedIp.type == InternetAddressType.IPv6) {
      builder
        ..addByte(0x04)
        ..add(parsedIp.rawAddress);
    } else {
      final hostBytes = utf8.encode(bare);
      if (hostBytes.isEmpty || hostBytes.length > 255) {
        throw const _Socks5Exception(400, 'Invalid Target Host');
      }
      builder
        ..addByte(0x03) // ATYP = DOMAINNAME（远程 DNS）
        ..addByte(hostBytes.length)
        ..add(hostBytes);
    }
    builder
      ..addByte((port >> 8) & 0xff)
      ..addByte(port & 0xff);
    return builder.takeBytes();
  }

  Future<void> _relayBidirectional({
    required Socket client,
    required _SocketReader clientReader,
    required Socket remote,
    required _SocketReader remoteReader,
  }) async {
    final initialClientBytes = clientReader.detachBuffer();
    if (initialClientBytes.isNotEmpty) {
      remote.add(initialClientBytes);
    }
    final initialRemoteBytes = remoteReader.detachBuffer();
    if (initialRemoteBytes.isNotEmpty) {
      client.add(initialRemoteBytes);
    }

    final clientStream = clientReader.detachStream();
    final remoteStream = remoteReader.detachStream();
    final c2r = _pump(clientStream, remote);
    final r2c = _pump(remoteStream, client);
    await Future.wait([c2r, r2c]);
  }

  Future<void> _pump(Stream<Uint8List> source, Socket sink) async {
    final done = Completer<void>();
    var hadError = false;
    final sub = source.listen(
      (data) {
        try {
          sink.add(data);
        } catch (_) {
          hadError = true;
          if (!done.isCompleted) {
            done.complete();
          }
        }
      },
      onError: (_) {
        hadError = true;
        if (!done.isCompleted) {
          done.complete();
        }
      },
      onDone: () {
        if (!done.isCompleted) {
          done.complete();
        }
      },
      cancelOnError: true,
    );
    await done.future;
    await sub.cancel();
    if (hadError) {
      sink.destroy();
    } else {
      try {
        await sink.flush();
        await sink.close();
      } catch (_) {
        sink.destroy();
      }
    }
  }

  bool _isAuthorized(String? header) {
    if (header == null || header.isEmpty) {
      return false;
    }
    final expected = 'Basic ${base64Encode(utf8.encode('$_username:$_password'))}';
    final a = utf8.encode(header);
    final b = utf8.encode(expected);
    if (a.length != b.length) {
      return false;
    }
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  Future<void> _sendAuthRequired(Socket socket) async {
    socket.add(latin1.encode(
      'HTTP/1.1 407 Proxy Authentication Required\r\n'
      'Proxy-Authenticate: Basic realm="Golive"\r\n'
      'Content-Length: 0\r\n'
      'Connection: close\r\n\r\n',
    ));
    await socket.flush();
  }

  Future<void> _sendSimpleResponse(Socket socket, int code, String reason) async {
    socket.add(latin1.encode(
      'HTTP/1.1 $code $reason\r\n'
      'Content-Length: 0\r\n'
      'Connection: close\r\n\r\n',
    ));
    await socket.flush();
  }

  Future<void> _safeSendError(Socket socket, int code, String reason) async {
    try {
      await _sendSimpleResponse(socket, code, reason);
    } catch (_) {}
  }

  static (String, int)? _splitHostPort(String authority) {
    final trimmed = authority.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    if (trimmed.startsWith('[')) {
      final end = trimmed.indexOf(']');
      if (end <= 1 || end + 2 > trimmed.length || trimmed[end + 1] != ':') {
        return null;
      }
      final host = trimmed.substring(1, end);
      final port = int.tryParse(trimmed.substring(end + 2));
      if (port == null || port < 1 || port > 65535) {
        return null;
      }
      return (host, port);
    }
    final colon = trimmed.lastIndexOf(':');
    if (colon <= 0) {
      return null;
    }
    final host = trimmed.substring(0, colon);
    final port = int.tryParse(trimmed.substring(colon + 1));
    if (port == null || port < 1 || port > 65535) {
      return null;
    }
    return (host, port);
  }

  static String _generateToken() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}

class _Socks5Exception implements Exception {
  const _Socks5Exception(this.httpStatus, this.reasonPhrase);

  final int httpStatus;
  final String reasonPhrase;
}

class _HeaderReadResult {
  const _HeaderReadResult(this.bytes);

  final Uint8List bytes;
}

/// 可缓冲并无损交接剩余字节的 Socket 读取器（避免广播流丢包）。
class _SocketReader {
  _SocketReader(Socket socket) {
    _controller = StreamController<Uint8List>();
    _sub = socket.listen(
      (data) {
        if (_handedOff) {
          _controller.add(data);
          return;
        }
        _buffer.add(data);
        _wake();
      },
      onError: (Object error, StackTrace stackTrace) {
        if (_handedOff) {
          _controller.addError(error, stackTrace);
          return;
        }
        _error = error;
        _closed = true;
        _wake();
      },
      onDone: () {
        if (_handedOff) {
          _controller.close();
          return;
        }
        _closed = true;
        _wake();
      },
    );
  }

  late final StreamController<Uint8List> _controller;
  late final StreamSubscription<Uint8List> _sub;
  final BytesBuilder _buffer = BytesBuilder(copy: false);
  Completer<void>? _waiter;
  bool _closed = false;
  bool _handedOff = false;
  Object? _error;

  void _wake() {
    final w = _waiter;
    _waiter = null;
    if (w != null && !w.isCompleted) {
      w.complete();
    }
  }

  Future<_HeaderReadResult?> readUntilHeadersEnd({
    required int maxBytes,
    required Duration timeout,
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      final bytes = _buffer.takeBytes();
      final endIndex = _findHeaderTerminator(bytes);
      if (endIndex >= 0) {
        final headerBytes = Uint8List.sublistView(bytes, 0, endIndex + 4);
        if (endIndex + 4 < bytes.length) {
          _buffer.add(Uint8List.sublistView(bytes, endIndex + 4));
        }
        return _HeaderReadResult(Uint8List.fromList(headerBytes));
      }
      if (bytes.length > maxBytes) {
        throw const _Socks5Exception(431, 'Request Header Fields Too Large');
      }
      if (bytes.isNotEmpty) {
        _buffer.add(bytes);
      }
      if (_error != null) {
        throw _error!;
      }
      if (_closed) {
        return null;
      }
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw TimeoutException('Header read timeout');
      }
      final waiter = _waiter = Completer<void>();
      await waiter.future.timeout(remaining);
    }
  }

  Future<Uint8List> readExact(int count, {required Duration timeout}) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      final bytes = _buffer.takeBytes();
      if (bytes.length >= count) {
        final out = Uint8List.fromList(Uint8List.sublistView(bytes, 0, count));
        if (bytes.length > count) {
          _buffer.add(Uint8List.sublistView(bytes, count));
        }
        return out;
      }
      if (bytes.isNotEmpty) {
        _buffer.add(bytes);
      }
      if (_error != null) {
        throw _error!;
      }
      if (_closed) {
        throw const _Socks5Exception(502, 'Unexpected EOF');
      }
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw TimeoutException('SOCKS5 read timeout');
      }
      final waiter = _waiter = Completer<void>();
      await waiter.future.timeout(remaining);
    }
  }

  Uint8List detachBuffer() => _buffer.takeBytes();

  Stream<Uint8List> detachStream() {
    _handedOff = true;
    if (_error != null) {
      _controller.addError(_error!);
    }
    if (_closed) {
      unawaited(_controller.close());
    }
    return _controller.stream;
  }

  Future<void> dispose() async {
    await _sub.cancel();
    if (!_controller.isClosed) {
      await _controller.close();
    }
  }

  static int _findHeaderTerminator(Uint8List bytes) {
    for (var i = 0; i <= bytes.length - 4; i++) {
      if (bytes[i] == 0x0d && bytes[i + 1] == 0x0a && bytes[i + 2] == 0x0d && bytes[i + 3] == 0x0a) {
        return i;
      }
    }
    return -1;
  }
}
