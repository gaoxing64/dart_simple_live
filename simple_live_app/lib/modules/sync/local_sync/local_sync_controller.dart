import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/base_controller.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';
import 'package:simple_live_app/requests/sync_client_request.dart';
import 'package:simple_live_app/routes/app_navigation.dart';
import 'package:simple_live_app/routes/route_path.dart';
import 'package:simple_live_app/services/sync_service.dart';

class LocalSyncController extends BaseController {
  final String? address;
  LocalSyncController(this.address);

  TextEditingController addressController = TextEditingController();
  SyncClientRequest request = SyncClientRequest();
  String _pendingToken = '';

  @override
  void onInit() {
    _startSyncService();
    super.onInit();
  }

  Future<void> _startSyncService() async {
    await SyncService.instance.acquireServer();
    SyncService.instance.refreshClients();
    initConnect();
  }

  void initConnect() {
    if (address != null && address!.isNotEmpty) {
      final parsed = SyncService.parsePairingPayload(address!);
      if (parsed.addresses.isNotEmpty) {
        addressController.text = parsed.addresses.first;
        _pendingToken = parsed.token;
        connect();
      }
    }
  }

  void connect() async {
    var rawAddress = addressController.text.trim();
    if (rawAddress.isEmpty) {
      AppOverlay.showToast("请输入地址");
      return;
    }
    final parsed = SyncService.parsePairingPayload(rawAddress);
    var host = parsed.addresses.isNotEmpty ? parsed.addresses.first : rawAddress;
    var token = parsed.token.isNotEmpty ? parsed.token : _pendingToken;
    _pendingToken = '';

    if (host.startsWith('http')) {
      var uri = Uri.tryParse(host);
      if (uri != null) {
        host = uri.host;
      }
    } else if (host.contains(':')) {
      var parts = host.split(":");
      host = parts.first;
    }

    var client = SyncClinet(
      id: 'manual',
      address: host,
      port: parsed.port,
      name: "手动输入",
      type: Platform.operatingSystem,
      token: token,
    );
    connectClient(client);
  }

  void connectClient(SyncClinet client) async {
    try {
      var resolvedClient = client;
      if (resolvedClient.token.isEmpty) {
        final inputToken = await Utils.showEditTextDialog(
          '',
          title: '输入配对令牌',
          hintText: '请在接收端“本机信息”中查看或扫码连接',
        );
        if (inputToken == null || inputToken.trim().isEmpty) {
          return;
        }
        resolvedClient = SyncClinet(
          id: client.id,
          name: client.name,
          address: client.address,
          port: client.port,
          type: client.type,
          token: inputToken.trim(),
        );
      }
      AppOverlay.showLoading(msg: "连接中...");
      var info = await request.getClientInfo(resolvedClient);
      _pendingToken = '';
      AppNavigator.toSyncDevice(resolvedClient, info);
    } catch (e) {
      AppOverlay.showToast("连接失败: ${LogSanitizer.sanitizeError(e)}");
    } finally {
      AppOverlay.dismissLoading();
    }
  }

  void toScanQr() async {
    var result = await AppRouter.pushNamed<String>(RoutePath.kSyncScan);
    if (result == null || result.isEmpty) {
      return;
    }
    final parsed = SyncService.parsePairingPayload(result);
    _pendingToken = parsed.token;
    if (parsed.addresses.length >= 2) {
      showPickerAddress(parsed.addresses);
    } else if (parsed.addresses.isNotEmpty) {
      addressController.text = parsed.addresses.first;
      connect();
    }
  }

  void showPickerAddress(List<String> addressList) {
    AppOverlay.showToast("扫描到多个地址，请选择一个连接");
    Utils.showBottomSheet(
      title: '请选择地址',
      child: ListView.builder(
        itemBuilder: (_, i) {
          return PressSurface(
            fill: AppPalette.transparent,
            shape: AppShape.none,
            onPressed: () {
              AppRouter.pop();
              addressController.text = addressList[i];
              connect();
            },
            child: ListRow(
              title: Text(addressList[i]),
            ),
          );
        },
        itemCount: addressList.length,
      ),
    );
  }

  void showInfo() {
    Utils.showBottomSheet(
      title: "本机信息",
      child: Obx(
        () => Column(
          children: [
            Visibility(
              visible: SyncService.instance.httpRunning.value,
              child: GestureDetector(
                onTap: AppRouter.pop,
                child: QrImageView(
                  data: SyncService.instance.buildPairingPayload(),
                  version: QrVersions.auto,
                  backgroundColor: AppPalette.white,
                  padding: AppStyle.edgeInsetsA12,
                  size: 200,
                ),
              ),
            ),
            AppStyle.vGap16,
            Visibility(
              visible: SyncService.instance.httpRunning.value,
              child: Text(
                '服务已启动：${SyncService.instance.ipAddress.value.split(';').map((e) => '$e:${SyncService.httpPort}').join('；')}',
                textAlign: TextAlign.center,
              ),
            ),
            if (SyncService.instance.httpRunning.value) ...[
              AppStyle.vGap8,
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: SelectableText(
                      '配对令牌：${SyncService.instance.pairingToken.value}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  IconButton(
                    tooltip: '复制配对令牌',
                    icon: const Icon(AppIcons.copyRounded, size: 18),
                    onPressed: () => Utils.copyToClipboard(SyncService.instance.pairingToken.value),
                  ),
                ],
              ),
            ],
            Visibility(
              visible: !SyncService.instance.httpRunning.value,
              child: Text(
                'HTTP服务未启动：${SyncService.instance.httpErrorMsg}，请尝试重启应用',
                textAlign: TextAlign.center,
              ),
            ),
            AppStyle.vGap12,
            Visibility(
              visible: SyncService.instance.httpRunning.value,
              child: const Text(
                "请使用其他 Golive 客户端扫描上方二维码\n（含一次性配对令牌；离开本页后自动关闭服务）",
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void onClose() {
    addressController.dispose();
    SyncService.instance.releaseServer();
    super.onClose();
  }
}
