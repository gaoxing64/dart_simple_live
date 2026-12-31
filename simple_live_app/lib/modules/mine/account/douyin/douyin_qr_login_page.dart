import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/widgets/m3e_loading_indicator.dart';

import 'douyin_qr_login_controller.dart';

class DouyinQrLoginPage extends GetView<DouyinQrLoginController> {
  const DouyinQrLoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text('${controller.site.name}扫码登录'),
        actions: [
          Obx(
            () => controller.isInteractive.value
                ? TextButton.icon(
                    onPressed: controller.backToQrCode,
                    icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                    label: const Text('返回二维码'),
                  )
                : IconButton(
                    tooltip: '刷新二维码',
                    onPressed: controller.phase.value == DouyinQrPhase.rateLimited ? null : controller.refreshQrCode,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
          ),
        ],
      ),
      body: Obx(() {
        final interactive = controller.isInteractive.value;
        final embedded = controller.isEmbeddedInPage;
        final showEmbeddedOverlay = interactive && embedded;

        return Stack(
          fit: StackFit.expand,
          children: [
            // 非 Linux 端始终保留真实尺寸 WebView 以避免合成停止或 rAF 节流；
            // 后台二维码态由上层不透明背景遮挡并禁用手势穿透。
            if (embedded)
              IgnorePointer(
                ignoring: !showEmbeddedOverlay,
                child: Column(
                  children: [
                    if (showEmbeddedOverlay) _InteractiveToolbar(controller),
                    Expanded(
                      child: controller.backend.buildView(
                        context,
                        interactive: showEmbeddedOverlay,
                      ),
                    ),
                  ],
                ),
              ),
            if (!showEmbeddedOverlay)
              ColoredBox(
                color: scheme.surface,
                child: Center(
                  child: SingleChildScrollView(
                    padding: AppStyle.edgeInsetsA24,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: _QrCard(controller: controller),
                    ),
                  ),
                ),
              ),
          ],
        );
      }),
    );
  }
}

class _InteractiveToolbar extends StatelessWidget {
  const _InteractiveToolbar(this.controller);

  final DouyinQrLoginController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                controller.statusMessage.value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ),
            IconButton(
              tooltip: '重新加载',
              visualDensity: VisualDensity.compact,
              onPressed: () => controller.backend.reload(),
              icon: const Icon(Icons.refresh_rounded, size: 18),
            ),
            AppStyle.hGap8,
            FilledButton.tonal(
              onPressed: () => controller.checkCookiesNow(manual: true),
              child: const Text('已登录，保存'),
            ),
          ],
        ),
      ),
    );
  }
}

class _QrCard extends StatelessWidget {
  const _QrCard({required this.controller});

  final DouyinQrLoginController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: AppStyle.edgeInsetsA24,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: M3EShape.radiusExtraLarge,
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Obx(() {
        final phase = controller.phase.value;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildVisualArea(context, phase),
            AppStyle.vGap16,
            _buildStatusBadge(context, phase),
            AppStyle.vGap12,
            Text(
              controller.statusMessage.value,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            if (controller.remainingSeconds.value > 0 &&
                (phase == DouyinQrPhase.waiting ||
                    phase == DouyinQrPhase.scanned ||
                    phase == DouyinQrPhase.rateLimited)) ...[
              AppStyle.vGap8,
              Text(
                '有效期剩余 ${controller.remainingSeconds.value} 秒',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: kTabularFigures,
                    ),
              ),
            ],
            const SizedBox(height: 20),
            _buildActions(context, phase),
          ],
        );
      }),
    );
  }

  Widget _buildVisualArea(BuildContext context, DouyinQrPhase phase) {
    final scheme = Theme.of(context).colorScheme;
    if (phase == DouyinQrPhase.loading || phase == DouyinQrPhase.verifying) {
      return const SizedBox(
        width: 220,
        height: 220,
        child: Center(child: M3ELoadingIndicator(size: 48)),
      );
    }
    if (phase == DouyinQrPhase.needsVerification && !controller.isEmbeddedInPage) {
      return SizedBox(
        width: 220,
        height: 180,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.verified_user_outlined,
              size: 56,
              color: scheme.primary,
            ),
            AppStyle.vGap12,
            Text(
              '独立验证窗口已打开',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
      );
    }
    if (phase == DouyinQrPhase.error) {
      return SizedBox(
        width: 220,
        height: 180,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 52,
              color: scheme.error,
            ),
            AppStyle.vGap12,
            Text(
              '二维码加载失败',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
      );
    }

    final qrWidget = _buildQrImage();
    final isExpired = phase == DouyinQrPhase.expired;
    return ClipRRect(
      borderRadius: M3EShape.radiusLargeIncreased,
      child: SizedBox(
        width: 220,
        height: 220,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: Colors.white,
              child: Padding(
                padding: AppStyle.edgeInsetsA12,
                child: Opacity(
                  opacity: isExpired ? 0.25 : 1.0,
                  child: qrWidget,
                ),
              ),
            ),
            if (isExpired)
              Center(
                child: FilledButton.icon(
                  onPressed: controller.refreshQrCode,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('刷新二维码'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildQrImage() {
    final bytes = controller.qrcodeBytes.value;
    if (bytes != null && bytes.isNotEmpty) {
      return Image.memory(
        bytes,
        fit: BoxFit.contain,
        gaplessPlayback: true,
      );
    }
    final url = controller.qrcodeIndexUrl.value;
    if (url.isNotEmpty) {
      return QrImageView(
        data: url,
        version: QrVersions.auto,
        backgroundColor: Colors.white,
        padding: EdgeInsets.zero,
      );
    }
    return const Center(child: M3ELoadingIndicator(size: 36));
  }

  Widget _buildStatusBadge(BuildContext context, DouyinQrPhase phase) {
    final scheme = Theme.of(context).colorScheme;
    final (label, bg, fg) = switch (phase) {
      DouyinQrPhase.scanned => (
          '已扫描，待确认',
          scheme.primaryContainer,
          scheme.onPrimaryContainer,
        ),
      DouyinQrPhase.confirmed || DouyinQrPhase.verifying => (
          '已确认，同步中',
          scheme.tertiaryContainer,
          scheme.onTertiaryContainer,
        ),
      DouyinQrPhase.rateLimited => (
          '退避等待 ${controller.backoffSeconds.value}s',
          scheme.secondaryContainer,
          scheme.onSecondaryContainer,
        ),
      DouyinQrPhase.expired => (
          '二维码已过期',
          scheme.errorContainer,
          scheme.onErrorContainer,
        ),
      DouyinQrPhase.needsVerification => (
          '需完成安全验证',
          scheme.secondaryContainer,
          scheme.onSecondaryContainer,
        ),
      DouyinQrPhase.error => (
          '登录异常',
          scheme.errorContainer,
          scheme.onErrorContainer,
        ),
      DouyinQrPhase.success => (
          '登录成功',
          scheme.primaryContainer,
          scheme.onPrimaryContainer,
        ),
      DouyinQrPhase.loading || DouyinQrPhase.waiting => (
          '等待扫码',
          scheme.surfaceContainerHighest,
          scheme.onSurfaceVariant,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: M3EShape.radiusFull,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: fg,
          fontFeatures: kTabularFigures,
        ),
      ),
    );
  }

  Widget _buildActions(BuildContext context, DouyinQrPhase phase) {
    if (phase == DouyinQrPhase.needsVerification && !controller.isEmbeddedInPage) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton(
            onPressed: () => controller.checkCookiesNow(manual: true),
            child: const Text('已登录，立即检测'),
          ),
          AppStyle.vGap8,
          FilledButton.tonal(
            onPressed: () => controller.openOfficialVerification(),
            child: const Text('重新打开验证窗口'),
          ),
          AppStyle.vGap8,
          TextButton(
            onPressed: controller.backToQrCode,
            child: const Text('返回二维码'),
          ),
        ],
      );
    }

    if (phase == DouyinQrPhase.error) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton(
            onPressed: () => controller.startSession(),
            child: const Text('重试'),
          ),
          AppStyle.vGap8,
          FilledButton.tonal(
            onPressed: controller.switchEntryUrl,
            child: const Text('切换备用入口'),
          ),
          AppStyle.vGap8,
          TextButton(
            onPressed: () => controller.openOfficialVerification(),
            child: const Text('遇到问题？打开官方登录页'),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (phase == DouyinQrPhase.expired) ...[
          FilledButton(
            onPressed: controller.refreshQrCode,
            child: const Text('刷新二维码'),
          ),
          AppStyle.vGap8,
        ],
        TextButton(
          onPressed: () => controller.openOfficialVerification(),
          child: const Text('遇到问题？打开官方登录页'),
        ),
      ],
    );
  }
}
