import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:qr_code_scanner_plus/qr_code_scanner_plus.dart';
import 'package:simple_live_app/app/controller/base_controller.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/routes/route_path.dart';

class SyncScanQRControlelr extends BaseController {
  final GlobalKey qrKey = GlobalKey(debugLabel: 'QR');
  QRViewController? qrController;
  StreamSubscription<Barcode>? barcodeStreamSubscription;
  bool pause = false;
  void onQRViewCreated(QRViewController controller) {
    qrController = controller;
    barcodeStreamSubscription = qrController!.scannedDataStream.listen((scanData) async {
      Log.d("扫码成功 (format: ${scanData.format})");
      if (pause) {
        return;
      }
      pause = true;
      // 扫码成功后暂停摄像头
      await controller.pauseCamera();
      var code = scanData.code ?? "";
      // 处理扫码结果
      if (code.isEmpty) {
        pause = false;
        await controller.resumeCamera();
        return;
      }

      // 如果是5位字符串，为房间号
      if (code.length == 5) {
        AppRouter.offNamed(RoutePath.kRemoteSyncRoom, arguments: code);
        return;
      } else {
        var addressList = code.split(";");
        if (addressList.length >= 2) {
          //弹窗选择
          showPickerAddress(addressList);
        } else {
          AppRouter.pop(code);
        }
      }
    });
  }

  void showPickerAddress(List<String> addressList) async {
    AppOverlay.showToast("扫描到多个地址，请选择一个连接");
    var address = await Utils.showBottomSheet(
      title: '请选择地址',
      child: ListView.builder(
        itemBuilder: (_, i) {
          return PressSurface(
            fill: AppPalette.transparent,
            shape: AppShape.none,
            onPressed: () {
              AppRouter.pop(addressList[i]);
            },
            child: ListRow(
              title: Text(addressList[i]),
            ),
          );
        },
        itemCount: addressList.length,
      ),
    );
    if (address != null && address.isNotEmpty) {
      AppRouter.pop(address);
    }
  }

  @override
  void onClose() {
    barcodeStreamSubscription?.cancel();
    super.onClose();
  }
}
