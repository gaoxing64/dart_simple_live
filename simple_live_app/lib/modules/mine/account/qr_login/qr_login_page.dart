import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/modules/mine/account/qr_login/qr_login_controller.dart';
import 'package:simple_live_app/widgets/m3e_loading_indicator.dart';

class QRLoginPage extends GetView<QRLoginController> {
  const QRLoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text("${controller.site.name}账号登录")),
      body: Center(
        child: Padding(
          padding: AppStyle.edgeInsetsA24,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Container(
              padding: AppStyle.edgeInsetsA24,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: M3EShape.radiusExtraLarge,
                border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.45)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Obx(() {
                    if (controller.qrStatus.value == QRStatus.loading) {
                      return const SizedBox(
                        width: 200,
                        height: 200,
                        child: Center(child: M3ELoadingIndicator(size: 48)),
                      );
                    }
                    if (controller.qrStatus.value == QRStatus.failed) {
                      return SizedBox(
                        width: 200,
                        height: 200,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              "二维码加载失败",
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                            AppStyle.vGap12,
                            FilledButton.tonal(
                              onPressed: controller.loadQRCode,
                              child: const Text("重试"),
                            ),
                          ],
                        ),
                      );
                    }
                    return Column(
                      children: [
                        ClipRRect(
                          borderRadius: M3EShape.radiusLargeIncreased,
                          child: QrImageView(
                            data: controller.qrcodeUrl.value,
                            version: QrVersions.auto,
                            backgroundColor: Colors.white,
                            size: 200.0,
                            padding: AppStyle.edgeInsetsA12,
                          ),
                        ),
                        if (controller.qrStatus.value == QRStatus.scanned) ...[
                          AppStyle.vGap12,
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer,
                              borderRadius: M3EShape.radiusFull,
                            ),
                            child: Text(
                              "已扫描，请在手机上确认登录",
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: scheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ],
                    );
                  }),
                  AppStyle.vGap16,
                  Text(
                    "请使用${controller.site.name}手机客户端扫描二维码登录",
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
