import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:livecore/livecore.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/modules/mine/account/qr_login/qr_login_controller.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';

class QRLoginPage extends GetView<QRLoginController> {
  const QRLoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return PrismPageScaffold(
      title: '${controller.site.name}账号登录',
      body: Center(
        child: Padding(
          padding: AppStyle.edgeInsetsA24,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: SettingsCard(
              radius: AppCorner.xxl,
              child: Padding(
                padding: AppStyle.edgeInsetsA24,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Obx(() {
                      if (controller.qrStatus.value == QRStatus.loading) {
                        return const SizedBox(
                          width: 200,
                          height: 200,
                          child: Center(child: ActivityIndicator(size: 36)),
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
                                '二维码加载失败',
                                style: AppTextStyle.subheadline.of(context).copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                              ),
                              AppStyle.vGap12,
                              FilledButton(
                                onPressed: controller.loadQRCode,
                                child: const Text('重试'),
                              ),
                            ],
                          ),
                        );
                      }
                      return Column(
                        children: [
                          ClipRSuperellipse(
                            borderRadius: AppRadius.lg,
                            child: QrImageView(
                              data: controller.qrcodeUrl.value,
                              version: QrVersions.auto,
                              backgroundColor: AppPalette.white,
                              size: 200.0,
                              padding: AppStyle.edgeInsetsA12,
                            ),
                          ),
                          if (controller.qrStatus.value == QRStatus.scanned) ...[
                            AppStyle.vGap12,
                            DecoratedBox(
                              decoration: ShapeDecoration(
                                color: scheme.primaryContainer,
                                shape: AppShape.full,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                child: Text(
                                  '已扫描，请在手机上确认登录',
                                  style: AppTextStyle.caption1
                                      .of(context, emphasized: true)
                                      .copyWith(color: scheme.onPrimaryContainer),
                                ),
                              ),
                            ),
                          ],
                        ],
                      );
                    }),
                    AppStyle.vGap16,
                    Text(
                      '请使用${controller.site.name}手机客户端扫描二维码登录',
                      textAlign: TextAlign.center,
                      style: AppTextStyle.footnote.of(context).copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
