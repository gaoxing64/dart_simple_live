import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/event_bus.dart';
import 'package:simple_live_app/models/db/account.dart';
import 'package:simple_live_app/services/sync_service.dart';

void main() {
  group('SyncService security', () {
    test('pairing token format, constant-time verify, and payload parsing', () {
      final token = SyncService.generatePairingToken();
      expect(token.length, 32);
      expect(SyncService.verifyTokenConstantTime(token, token), isTrue);
      expect(SyncService.verifyTokenConstantTime(token, '${token.substring(0, 31)}z'), isFalse);
      expect(SyncService.verifyTokenConstantTime(token, ''), isFalse);

      final service = SyncService();
      service.ipAddress.value = '192.168.1.10;192.168.1.11';
      service.pairingToken.value = token;
      final parsed = SyncService.parsePairingPayload(service.buildPairingPayload());
      expect(parsed.addresses, ['192.168.1.10', '192.168.1.11']);
      expect(parsed.port, SyncService.httpPort);
      expect(parsed.token, token);

      final legacy = SyncService.parsePairingPayload('192.168.1.20');
      expect(legacy.addresses, ['192.168.1.20']);
      expect(legacy.token, isEmpty);
    });

    test('router rejects missing/invalid token with 401 and rate-limits after 5 failures', () async {
      final service = SyncService()..notifyCallback = (_) {};
      service.pairingToken.value = SyncService.generatePairingToken();
      final handler = service.buildRouter().call;

      final payload = jsonEncode(
        Account(
          id: '0',
          siteId: Constant.kBiliBili,
          credential: '{"cookie":"SESSDATA=secret"}',
          createdAt: 1,
          updatedAt: 2,
        ).toJson(),
      );

      for (var i = 0; i < SyncService.maxAuthFailures; i++) {
        final req = shelf.Request(
          'POST',
          Uri.parse('http://127.0.0.1:${SyncService.httpPort}/sync/account/account'),
          headers: {SyncService.tokenHeader: 'wrong'},
          body: payload,
        );
        final resp = await handler(req);
        expect(resp.statusCode, HttpStatus.unauthorized);
      }

      final lockedReq = shelf.Request(
        'POST',
        Uri.parse('http://127.0.0.1:${SyncService.httpPort}/sync/account/account'),
        headers: {SyncService.tokenHeader: service.pairingToken.value},
        body: payload,
      );
      final lockedResp = await handler(lockedReq);
      expect(lockedResp.statusCode, HttpStatus.tooManyRequests);
    });

    test('account sync requires receiver confirmation even with valid token', () async {
      final service = SyncService()..notifyCallback = (_) {};
      service.pairingToken.value = SyncService.generatePairingToken();
      final received = <Account>[];
      final sub = EventBus.instance.listen(Constant.kUpdateAccount, (data) {
        if (data is Account) received.add(data);
      });
      addTearDown(sub.cancel);

      final payload = jsonEncode(
        Account(
          id: '0',
          siteId: Constant.kBiliBili,
          credential: '{"cookie":"SESSDATA=secret"}',
          createdAt: 1,
          updatedAt: 2,
        ).toJson(),
      );

      service.confirmReceiveCallback = (_, __) async => false;
      final denyResp = await service.buildRouter().call(
            shelf.Request(
              'POST',
              Uri.parse('http://127.0.0.1:${SyncService.httpPort}/sync/account/account'),
              headers: {SyncService.tokenHeader: service.pairingToken.value},
              body: payload,
            ),
          );
      final denyJson = jsonDecode(await denyResp.readAsString()) as Map<String, dynamic>;
      expect(denyJson['status'], isFalse);
      expect(received, isEmpty);

      service.confirmReceiveCallback = (_, __) async => true;
      final allowResp = await service.buildRouter().call(
            shelf.Request(
              'POST',
              Uri.parse('http://127.0.0.1:${SyncService.httpPort}/sync/account/account'),
              headers: {SyncService.tokenHeader: service.pairingToken.value},
              body: payload,
            ),
          );
      final allowJson = jsonDecode(await allowResp.readAsString()) as Map<String, dynamic>;
      expect(allowJson['status'], isTrue);
      expect(received.length, 1);
    });
  });
}
