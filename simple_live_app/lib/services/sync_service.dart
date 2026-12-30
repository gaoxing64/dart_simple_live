import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:network_info_plus/network_info_plus.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/event_bus.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';
import 'package:simple_live_app/models/db/account.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/models/db/follow_user_tag.dart';
import 'package:simple_live_app/models/db/history.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:udp/udp.dart';
import 'package:uuid/uuid.dart';

class SyncPairingPayload {
  final List<String> addresses;
  final int port;
  final String token;

  const SyncPairingPayload({
    required this.addresses,
    required this.port,
    required this.token,
  });
}

class SyncService extends GetxService {
  static SyncService get instance => Get.find<SyncService>();

  static const int udpPort = 23235;
  static const int httpPort = 23234;
  static const String tokenHeader = 'x-golive-sync-token';
  static const int maxRequestBodyBytes = 10 * 1024 * 1024;
  static const int maxAuthFailures = 5;
  static const Duration authLockDuration = Duration(seconds: 60);
  static const Duration idleShutdownDuration = Duration(minutes: 10);

  UDP? udp;
  RxList<SyncClinet> scanClients = <SyncClinet>[].obs;
  DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
  NetworkInfo networkInfo = NetworkInfo();
  HttpServer? server;
  var ipAddress = "".obs;
  var httpRunning = false.obs;
  var httpErrorMsg = "".obs;
  var pairingToken = "".obs;

  var deviceId = "";
  Timer? _idleTimer;
  int _activeConsumers = 0;

  final Map<String, List<DateTime>> _authFailures = {};

  /// 测试/扩展钩子：确认是否接收来自远端的敏感操作（账号同步、overlay 覆盖）。
  Future<bool> Function(String title, String message)? confirmReceiveCallback;

  /// 测试/扩展钩子：替代 `SmartDialog.showToast`（无 UI 环境安全调用）。
  void Function(String message)? notifyCallback;

  void _notify(String message) {
    final hook = notifyCallback;
    if (hook != null) {
      hook(message);
      return;
    }
    SmartDialog.showToast(message);
  }

  @override
  void onInit() {
    Log.d('SyncService ready (lazy mode)');
    deviceId = (const Uuid().v4()).split('-').first;
    // 安全加固：不再在应用启动时无条件监听 0.0.0.0:23234 与 UDP 端口；
    // 仅在用户打开局域网同步页时按需调用 startServer()。
    super.onInit();
  }

  /// 生成 128-bit 随机一次性配对令牌。
  static String generatePairingToken() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// 常量时间字符串比较，降低时序侧信道风险。
  static bool verifyTokenConstantTime(String expected, String provided) {
    if (expected.isEmpty || provided.isEmpty) {
      return false;
    }
    final a = utf8.encode(expected);
    final b = utf8.encode(provided);
    if (a.length != b.length) {
      return false;
    }
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  /// 构造二维码配对负载（包含当前地址列表、端口和一次性令牌）。
  String buildPairingPayload() {
    final addresses = ipAddress.value.split(';').where((e) => e.trim().isNotEmpty).toList();
    return jsonEncode({
      'type': 'golive-lan-sync',
      'v': 2,
      'addresses': addresses,
      'port': httpPort,
      'token': pairingToken.value,
    });
  }

  /// 解析扫码或输入的配对信息（兼容旧版纯 IP/分号分隔地址字符串）。
  static SyncPairingPayload parsePairingPayload(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map) {
          final addrs =
              (decoded['addresses'] as List?)?.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList() ??
                  <String>[];
          final port = decoded['port'] is int ? decoded['port'] as int : httpPort;
          final token = decoded['token']?.toString() ?? '';
          return SyncPairingPayload(addresses: addrs, port: port, token: token);
        }
      } catch (_) {
        // 回退按地址字符串解析
      }
    }
    final addrs = trimmed.split(';').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    return SyncPairingPayload(addresses: addrs, port: httpPort, token: '');
  }

  /// 进入局域网同步页时按需启动监听。
  Future<void> acquireServer() async {
    _activeConsumers++;
    _resetIdleTimer();
    await startServer();
  }

  /// 离开局域网同步页时释放引用，无使用者时自动关闭服务。
  Future<void> releaseServer() async {
    if (_activeConsumers > 0) {
      _activeConsumers--;
    }
    if (_activeConsumers == 0) {
      await stopServer();
    }
  }

  void _resetIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = Timer(idleShutdownDuration, () {
      if (_activeConsumers == 0) {
        stopServer();
      }
    });
  }

  Future<void>? _startingFuture;

  Future<void> startServer() async {
    if (httpRunning.value && server != null) {
      return;
    }
    final existing = _startingFuture;
    if (existing != null) {
      return existing;
    }
    final future = () async {
      pairingToken.value = generatePairingToken();
      _authFailures.clear();
      await listenUDP();
      await initServer();
    }();
    _startingFuture = future;
    try {
      await future;
    } finally {
      if (identical(_startingFuture, future)) {
        _startingFuture = null;
      }
    }
  }

  Future<void> stopServer() async {
    _idleTimer?.cancel();
    _idleTimer = null;
    try {
      udp?.close();
    } catch (_) {}
    udp = null;
    try {
      await server?.close(force: true);
    } catch (_) {}
    server = null;
    httpRunning.value = false;
    pairingToken.value = "";
    _authFailures.clear();
    Log.d('SyncService stopped');
  }

  /// 监听其他端UDP广播的回复
  Future<void> listenUDP() async {
    if (udp != null) {
      return;
    }
    try {
      udp = await UDP.bind(Endpoint.any(port: const Port(udpPort)));
      udp!.asStream().listen(listenUdp);
    } catch (e) {
      Log.w('UDP监听启动失败: ${LogSanitizer.sanitizeError(e)}');
    }
  }

  void listenUdp(Datagram? datagram) {
    if (datagram == null) {
      return;
    }
    var str = utf8.decode(datagram.data, allowMalformed: true);
    if (str.startsWith('{') && str.endsWith('}')) {
      try {
        var data = json.decode(str);
        if (data['id'] == deviceId) {
          return;
        }
        if (data["type"] == "hello") {
          if (httpRunning.value) {
            sendInfo();
          }
          return;
        }
        var address = datagram.address.address;
        var index = scanClients.indexWhere((element) => element.address == address);
        if (index == -1) {
          scanClients.add(
            SyncClinet(
              id: data['id'].toString(),
              name: data['name'].toString(),
              address: address,
              port: httpPort,
              type: data['type'].toString(),
            ),
          );
        }
      } catch (_) {
        // 忽略非法 UDP 载荷
      }
    }
  }

  /// 发送UDP广播至其他端
  Future<void> sendHello() async {
    if (udp == null) {
      await listenUDP();
    }
    await udp?.send(
      utf8.encode(json.encode({
        "id": deviceId,
        "type": "hello",
      })),
      Endpoint.broadcast(
        port: const Port(udpPort),
      ),
    );
    Log.i("send udp: hello");
  }

  /// UDP广播自身信息（不包含系统用户名/计算机名等可识别个人信息）。
  Future<void> sendInfo() async {
    var name = await getDeviceName();
    var data = {
      "id": deviceId,
      "type": Platform.operatingSystem,
      "name": name,
    };

    await udp?.send(
      utf8.encode(json.encode(data)),
      Endpoint.broadcast(
        port: const Port(udpPort),
      ),
    );
    Log.i("send udp info: $data");
  }

  /// 返回去 PII 的设备显示名称（Windows 不再广播 `info.userName`，macOS/iOS 不再广播主机名/个人设备名）。
  Future<String> getDeviceName() async {
    var name = "Golive-${Platform.operatingSystem}";
    try {
      if (Platform.isAndroid) {
        var info = await deviceInfo.androidInfo;
        name = info.model;
      } else if (Platform.isIOS) {
        name = "Golive-iOS";
      } else if (Platform.isMacOS) {
        name = "Golive-macOS";
      } else if (Platform.isLinux) {
        name = "Golive-Linux";
      } else if (Platform.isWindows) {
        name = "Golive-Windows";
      }
    } catch (_) {
      // 回退默认通用名称
    }
    return name;
  }

  void refreshClients() {
    scanClients.clear();
    sendHello();
  }

  Future<String> getLocalIP() async {
    String? ip = "";
    try {
      ip = await networkInfo.getWifiIP();
    } catch (e) {
      Log.logPrint(e);
    }
    try {
      if (ip == null || ip.isEmpty) {
        var interfaces = await NetworkInterface.list();
        var ipList = <String>[];
        for (var interface in interfaces) {
          for (var addr in interface.addresses) {
            if (addr.type.name == 'IPv4' && !addr.address.startsWith('127') && !addr.isMulticast && !addr.isLoopback) {
              ipList.add(addr.address);
              break;
            }
          }
        }
        ip = ipList.join(';');
      }
    } catch (e) {
      Log.logPrint(e);
    }
    return ip ?? "";
  }

  /// 初始化HTTP服务（修复局部 `var server` 遮蔽成员字段导致无法 close 的 Bug）。
  Future<void> initServer() async {
    try {
      final router = buildRouter();
      final boundServer = await shelf_io.serve(
        router.call,
        InternetAddress.anyIPv4,
        httpPort,
      );
      boundServer.autoCompress = true;
      server = boundServer;
      httpRunning.value = true;
      httpErrorMsg.value = "";

      final ip = await getLocalIP();
      ipAddress.value = ip;

      Log.d('Serving LAN sync at http://$ip:${boundServer.port}');
    } catch (e) {
      httpErrorMsg.value = LogSanitizer.sanitizeError(e);
      Log.logPrint(e);
    }
  }

  Router buildRouter() {
    final serverRouter = Router();
    serverRouter.get('/', _helloRequest);
    serverRouter.get('/info', _infoRequest);
    serverRouter.post('/sync/follow', _syncFollowUserRequest);
    serverRouter.post('/sync/tag', _syncFollowUserTagRequest);
    serverRouter.post('/sync/history', _syncHistoryRequest);
    serverRouter.post('/sync/blocked_word', _syncBlockedWordRequest);
    serverRouter.post('/sync/account/account', _syncAccountRequest);
    return serverRouter;
  }

  String _remoteAddress(shelf.Request request) {
    final conn = request.context['shelf.io.connection_info'];
    if (conn is HttpConnectionInfo) {
      return conn.remoteAddress.address;
    }
    return 'unknown';
  }

  shelf.Response? _authenticateRequest(shelf.Request request) {
    final remoteIp = _remoteAddress(request);
    final now = DateTime.now();
    final history = _authFailures[remoteIp];
    if (history != null) {
      history.removeWhere((t) => now.difference(t) > authLockDuration);
      if (history.length >= maxAuthFailures) {
        return shelf.Response(
          HttpStatus.tooManyRequests,
          body: json.encode({'status': false, 'message': '鉴权失败次数过多，请稍后再试'}),
          headers: {'Content-Type': 'application/json'},
        );
      }
    }

    final provided = request.headers[tokenHeader] ?? '';
    if (!verifyTokenConstantTime(pairingToken.value, provided)) {
      _authFailures.putIfAbsent(remoteIp, () => []).add(now);
      Log.w('局域网同步鉴权失败: route=${request.requestedUri.path}, from=$remoteIp');
      return shelf.Response(
        HttpStatus.unauthorized,
        body: json.encode({'status': false, 'message': '配对令牌无效'}),
        headers: {'Content-Type': 'application/json'},
      );
    }
    _authFailures.remove(remoteIp);
    _resetIdleTimer();
    return null;
  }

  Future<String?> _readBoundedBody(shelf.Request request) async {
    final contentLength = request.contentLength;
    if (contentLength != null && contentLength > maxRequestBodyBytes) {
      return null;
    }
    final bytes = <int>[];
    await for (final chunk in request.read()) {
      if (bytes.length + chunk.length > maxRequestBodyBytes) {
        return null;
      }
      bytes.addAll(chunk);
    }
    return utf8.decode(bytes);
  }

  Future<bool> _confirmAction(String title, String message) async {
    final hook = confirmReceiveCallback;
    if (hook != null) {
      return await hook(title, message);
    }
    return await Utils.showAlertDialog(
      message,
      title: title,
      confirm: '允许',
      cancel: '拒绝',
    );
  }

  shelf.Response _helloRequest(shelf.Request request) {
    return toJsonResponse({
      'status': true,
      'message': 'http server is running...',
      "version": 'Golive ${Platform.operatingSystem} v${Utils.packageInfo.version}',
    });
  }

  Future<shelf.Response> _infoRequest(shelf.Request request) async {
    var name = await getDeviceName();
    return toJsonResponse({
      "id": deviceId,
      'type': Platform.operatingSystem,
      'name': name,
      'version': Utils.packageInfo.version,
      'address': ipAddress.value,
      'port': httpPort,
    });
  }

  Future<shelf.Response> _syncFollowUserRequest(shelf.Request request) async {
    final authErr = _authenticateRequest(request);
    if (authErr != null) return authErr;
    try {
      final overlay = int.tryParse(request.requestedUri.queryParameters['overlay'] ?? '0') == 1;
      final body = await _readBoundedBody(request);
      if (body == null) {
        return shelf.Response(
          HttpStatus.requestEntityTooLarge,
          body: json.encode({'status': false, 'message': '请求体过大'}),
          headers: {'Content-Type': 'application/json'},
        );
      }
      final decoded = json.decode(body);
      if (decoded is! List) {
        return toJsonResponse({'status': false, 'message': '数据格式无效：需要数组'});
      }
      final parsedUsers = <FollowUser>[];
      for (final item in decoded) {
        if (item is! Map) {
          return toJsonResponse({'status': false, 'message': '数据格式无效：关注项格式错误'});
        }
        parsedUsers.add(FollowUser.fromJson(Map<String, dynamic>.from(item)));
      }
      Log.d('_syncFollowUserRequest: count=${parsedUsers.length}, overlay=$overlay');
      if (overlay) {
        final allowed = await _confirmAction(
          '确认覆盖关注列表',
          '来自 ${_remoteAddress(request)} 的设备请求覆盖本地关注列表（共 ${parsedUsers.length} 条），是否允许？',
        );
        if (!allowed) {
          return toJsonResponse({'status': false, 'message': '接收端已拒绝覆盖'});
        }
        await DBService.instance.followBox.clear();
      }
      for (final user in parsedUsers) {
        await DBService.instance.followBox.put(user.id, user);
      }

      _notify('已同步关注用户列表');
      EventBus.instance.emit(Constant.kUpdateFollow, 0);
      return toJsonResponse({'status': true, 'message': 'success'});
    } catch (e) {
      return toJsonResponse({'status': false, 'message': LogSanitizer.sanitizeError(e)});
    }
  }

  Future<shelf.Response> _syncFollowUserTagRequest(shelf.Request request) async {
    final authErr = _authenticateRequest(request);
    if (authErr != null) return authErr;
    try {
      final overlay = int.tryParse(request.requestedUri.queryParameters['overlay'] ?? '0') == 1;
      final body = await _readBoundedBody(request);
      if (body == null) {
        return shelf.Response(
          HttpStatus.requestEntityTooLarge,
          body: json.encode({'status': false, 'message': '请求体过大'}),
          headers: {'Content-Type': 'application/json'},
        );
      }
      final decoded = json.decode(body);
      if (decoded is! List) {
        return toJsonResponse({'status': false, 'message': '数据格式无效：需要数组'});
      }
      final parsedTags = <FollowUserTag>[];
      for (final item in decoded) {
        if (item is! Map) {
          return toJsonResponse({'status': false, 'message': '数据格式无效：分组项格式错误'});
        }
        parsedTags.add(FollowUserTag.fromJson(Map<String, dynamic>.from(item)));
      }
      Log.d('_syncFollowUserTagRequest: count=${parsedTags.length}, overlay=$overlay');
      if (overlay) {
        final allowed = await _confirmAction(
          '确认覆盖分组列表',
          '来自 ${_remoteAddress(request)} 的设备请求覆盖本地分组列表（共 ${parsedTags.length} 条），是否允许？',
        );
        if (!allowed) {
          return toJsonResponse({'status': false, 'message': '接收端已拒绝覆盖'});
        }
        await DBService.instance.tagBox.clear();
      }
      for (final tag in parsedTags) {
        await DBService.instance.tagBox.put(tag.id, tag);
      }

      _notify('已同步分组列表');
      EventBus.instance.emit(Constant.kUpdateFollow, 0);
      return toJsonResponse({'status': true, 'message': 'success'});
    } catch (e) {
      return toJsonResponse({'status': false, 'message': LogSanitizer.sanitizeError(e)});
    }
  }

  Future<shelf.Response> _syncHistoryRequest(shelf.Request request) async {
    final authErr = _authenticateRequest(request);
    if (authErr != null) return authErr;
    try {
      final overlay = int.tryParse(request.requestedUri.queryParameters['overlay'] ?? '0') == 1;
      final body = await _readBoundedBody(request);
      if (body == null) {
        return shelf.Response(
          HttpStatus.requestEntityTooLarge,
          body: json.encode({'status': false, 'message': '请求体过大'}),
          headers: {'Content-Type': 'application/json'},
        );
      }
      final decoded = json.decode(body);
      if (decoded is! List) {
        return toJsonResponse({'status': false, 'message': '数据格式无效：需要数组'});
      }
      final parsedHistories = <History>[];
      for (final item in decoded) {
        if (item is! Map) {
          return toJsonResponse({'status': false, 'message': '数据格式无效：观看记录格式错误'});
        }
        parsedHistories.add(History.fromJson(Map<String, dynamic>.from(item)));
      }
      Log.d('_syncHistoryRequest: count=${parsedHistories.length}, overlay=$overlay');
      if (overlay) {
        final allowed = await _confirmAction(
          '确认覆盖观看记录',
          '来自 ${_remoteAddress(request)} 的设备请求覆盖本地观看记录（共 ${parsedHistories.length} 条），是否允许？',
        );
        if (!allowed) {
          return toJsonResponse({'status': false, 'message': '接收端已拒绝覆盖'});
        }
        await DBService.instance.historyBox.clear();
      }
      for (final history in parsedHistories) {
        if (DBService.instance.historyBox.containsKey(history.id)) {
          var old = DBService.instance.historyBox.get(history.id);
          if (old!.updateTime.isAfter(history.updateTime)) {
            continue;
          }
        }
        await DBService.instance.addOrUpdateHistory(history);
      }

      _notify('已同步观看记录');
      EventBus.instance.emit(Constant.kUpdateHistory, 0);
      return toJsonResponse({'status': true, 'message': 'success'});
    } catch (e) {
      return toJsonResponse({'status': false, 'message': LogSanitizer.sanitizeError(e)});
    }
  }

  Future<shelf.Response> _syncBlockedWordRequest(shelf.Request request) async {
    final authErr = _authenticateRequest(request);
    if (authErr != null) return authErr;
    try {
      final overlay = int.tryParse(request.requestedUri.queryParameters['overlay'] ?? '0') == 1;
      final body = await _readBoundedBody(request);
      if (body == null) {
        return shelf.Response(
          HttpStatus.requestEntityTooLarge,
          body: json.encode({'status': false, 'message': '请求体过大'}),
          headers: {'Content-Type': 'application/json'},
        );
      }
      final decoded = json.decode(body);
      if (decoded is! List) {
        return toJsonResponse({'status': false, 'message': '数据格式无效：需要数组'});
      }
      final parsedWords = decoded.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
      Log.d('_syncBlockedWordRequest: count=${parsedWords.length}, overlay=$overlay');
      if (overlay) {
        final allowed = await _confirmAction(
          '确认覆盖屏蔽词',
          '来自 ${_remoteAddress(request)} 的设备请求覆盖本地屏蔽词（共 ${parsedWords.length} 条），是否允许？',
        );
        if (!allowed) {
          return toJsonResponse({'status': false, 'message': '接收端已拒绝覆盖'});
        }
        AppSettingsController.instance.clearShieldList();
      }
      for (final keyword in parsedWords) {
        AppSettingsController.instance.addShieldList(keyword);
      }
      _notify('已同步弹幕屏蔽词');
      return toJsonResponse({'status': true, 'message': 'success'});
    } catch (e) {
      return toJsonResponse({'status': false, 'message': LogSanitizer.sanitizeError(e)});
    }
  }

  /// 同步平台账号（必须经令牌鉴权 + 接收端弹窗确认；严禁日志输出请求体或凭证）。
  Future<shelf.Response> _syncAccountRequest(shelf.Request request) async {
    final authErr = _authenticateRequest(request);
    if (authErr != null) return authErr;
    try {
      final body = await _readBoundedBody(request);
      if (body == null) {
        return shelf.Response(
          HttpStatus.requestEntityTooLarge,
          body: json.encode({'status': false, 'message': '请求体过大'}),
          headers: {'Content-Type': 'application/json'},
        );
      }
      final jsonBody = json.decode(body);
      final account = Account.fromJson(jsonBody);
      Log.d('_syncAccountRequest: siteId=${account.siteId}, from=${_remoteAddress(request)}');

      final allowed = await _confirmAction(
        '确认接收平台账号',
        '来自 ${_remoteAddress(request)} 的设备请求同步【${account.siteId}】账号登录态，是否允许覆盖本地登录？',
      );
      if (!allowed) {
        return toJsonResponse({'status': false, 'message': '接收端已拒绝接收账号'});
      }

      _notify('已同步${account.siteId}账号');
      EventBus.instance.emit<Account>(Constant.kUpdateAccount, account);
      return toJsonResponse({'status': true, 'message': 'success'});
    } catch (e) {
      return toJsonResponse({'status': false, 'message': LogSanitizer.sanitizeError(e)});
    }
  }

  shelf.Response toJsonResponse(Map<String, dynamic> data) {
    return shelf.Response.ok(
      json.encode(data),
      headers: {
        'Content-Type': 'application/json',
      },
      encoding: Encoding.getByName('utf-8'),
    );
  }

  @override
  void onClose() {
    Log.d('SyncService close');
    stopServer();
    super.onClose();
  }
}

class SyncClinet {
  final String id;
  final String name;
  final String address;
  final int port;
  final String type;
  final String token;

  SyncClinet({
    required this.id,
    required this.name,
    required this.address,
    required this.port,
    required this.type,
    this.token = '',
  });
}
