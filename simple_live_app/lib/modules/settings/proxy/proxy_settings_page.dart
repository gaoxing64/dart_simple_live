import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/modules/settings/proxy/proxy_settings_controller.dart';
import 'package:simple_live_app/services/proxy/proxy_models.dart';
import 'package:simple_live_app/services/proxy/proxy_service.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/settings/m3e_segmented_group.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';
import 'package:simple_live_app/widgets/settings/settings_menu.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';

class ProxySettingsPage extends StatefulWidget {
  const ProxySettingsPage({super.key});

  @override
  State<ProxySettingsPage> createState() => _ProxySettingsPageState();
}

class _ProxySettingsPageState extends State<ProxySettingsPage> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<ProxySettingsController>();
    final proxyService = ProxyService.instance;

    return PrimaryScrollController(
      controller: _scrollController,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('网络代理'),
        ),
        body: Scrollbar(
          controller: _scrollController,
          child: ListView(
            controller: _scrollController,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              16,
              12,
              16,
              BottomPadding.of(context, minimum: 24),
            ),
            children: [
              Obx(
                () => _StatusBanner(
                  status: proxyService.effectiveStatus.value,
                  isRefreshing: proxyService.isRefreshing.value,
                  onRedetect: controller.redetectSystemProxy,
                ),
              ),
              const SettingsSectionHeader('代理模式', topPadding: 20),
              M3ESegmentedGroup(
                children: [
                  Obx(
                    () => SettingsMenu<int>(
                      title: '代理模式',
                      subtitle: '覆盖接口、封面、弹幕与视频流；国内外分流请使用代理软件规则组',
                      value: controller.selectedMode.value,
                      valueMap: {
                        ProxyMode.off.storageValue: ProxyMode.off.label,
                        ProxyMode.system.storageValue: ProxyMode.system.label,
                        ProxyMode.custom.storageValue: ProxyMode.custom.label,
                      },
                      onChanged: (value) => controller.setMode(value),
                    ),
                  ),
                ],
              ),
              Obx(() {
                if (controller.selectedMode.value != ProxyMode.custom.storageValue) {
                  return const SizedBox.shrink();
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SettingsSectionHeader('自定义代理', topPadding: 20),
                    SettingsCard(
                      child: Padding(
                        padding: AppStyle.edgeInsetsA16,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Obx(
                              () => SettingsMenu<int>(
                                title: '协议',
                                value: controller.selectedProtocol.value,
                                valueMap: {
                                  ProxyProtocol.http.storageValue: ProxyProtocol.http.label,
                                  ProxyProtocol.socks5.storageValue: ProxyProtocol.socks5.label,
                                },
                                onChanged: controller.setProtocol,
                              ),
                            ),
                            AppStyle.divider,
                            AppStyle.vGap12,
                            Obx(
                              () => TextField(
                                controller: controller.hostController,
                                keyboardType: TextInputType.url,
                                autofillHints: const [AutofillHints.url],
                                textInputAction: TextInputAction.next,
                                autocorrect: false,
                                decoration: InputDecoration(
                                  labelText: '服务器地址',
                                  hintText: '例如 127.0.0.1',
                                  errorText: controller.hostError.value,
                                  prefixIcon: const Icon(Remix.server_line),
                                ),
                              ),
                            ),
                            AppStyle.vGap12,
                            Obx(
                              () => TextField(
                                controller: controller.portController,
                                keyboardType: TextInputType.number,
                                textInputAction: TextInputAction.next,
                                autocorrect: false,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(5),
                                ],
                                decoration: InputDecoration(
                                  labelText: '端口',
                                  hintText: '1–65535',
                                  errorText: controller.portError.value,
                                  prefixIcon: const Icon(Remix.route_line),
                                ),
                              ),
                            ),
                            AppStyle.vGap12,
                            AutofillGroup(
                              onDisposeAction: AutofillContextAction.cancel,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  TextField(
                                    controller: controller.usernameController,
                                    keyboardType: TextInputType.text,
                                    autofillHints: const [AutofillHints.username],
                                    textInputAction: TextInputAction.next,
                                    autocorrect: false,
                                    decoration: const InputDecoration(
                                      labelText: '用户名（可选）',
                                      prefixIcon: Icon(Remix.user_3_line),
                                    ),
                                  ),
                                  AppStyle.vGap12,
                                  Obx(
                                    () => TextField(
                                      controller: controller.passwordController,
                                      keyboardType: TextInputType.visiblePassword,
                                      autofillHints: const [AutofillHints.password],
                                      textInputAction: TextInputAction.done,
                                      autocorrect: false,
                                      obscureText: controller.obscurePassword.value,
                                      onSubmitted: (_) => controller.saveAndApplyCustom(),
                                      decoration: InputDecoration(
                                        labelText: '密码（可选）',
                                        prefixIcon: const Icon(Remix.lock_password_line),
                                        suffixIcon: IconButton(
                                          tooltip: controller.obscurePassword.value ? '显示密码' : '隐藏密码',
                                          onPressed: controller.toggleObscurePassword,
                                          icon: Icon(
                                            controller.obscurePassword.value ? Remix.eye_off_line : Remix.eye_line,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            AppStyle.vGap16,
                            Obx(
                              () => FilledButton.icon(
                                onPressed: controller.isSaving.value ? null : controller.saveAndApplyCustom,
                                icon: controller.isSaving.value
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Remix.check_line),
                                label: const Text('保存并应用'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              }),
              Obx(() {
                if (controller.selectedMode.value == ProxyMode.off.storageValue) {
                  return const SizedBox.shrink();
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SettingsSectionHeader('绕过规则', topPadding: 20),
                    SettingsCard(
                      child: Padding(
                        padding: AppStyle.edgeInsetsA16,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '本机回环（如本地续流中转）与局域网私网始终自动直连；国内外站点分流请直接交由代理软件的规则组处理。',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                            AppStyle.vGap12,
                            TextField(
                              controller: controller.bypassController,
                              maxLines: 3,
                              minLines: 2,
                              autocorrect: false,
                              decoration: const InputDecoration(
                                labelText: '额外直连域名或 IP（可选）',
                                hintText: '多个规则用逗号、分号或换行分隔，例如 *.internal.test, 10.20.*',
                                alignLabelWithHint: true,
                              ),
                            ),
                            AppStyle.vGap12,
                            Align(
                              alignment: Alignment.centerRight,
                              child: OutlinedButton.icon(
                                onPressed: controller.saveBypassRules,
                                icon: const Icon(Remix.save_line, size: 18),
                                label: const Text('保存绕过规则'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SettingsSectionHeader('连通性测试', topPadding: 20),
                    SettingsCard(
                      child: Padding(
                        padding: AppStyle.edgeInsetsA16,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Obx(
                              () => OutlinedButton.icon(
                                onPressed: controller.isTesting.value ? null : controller.runConnectivityTest,
                                icon: controller.isTesting.value
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Remix.pulse_line),
                                label: const Text('测试代理连通性（Twitch）'),
                              ),
                            ),
                            Obx(() {
                              final result = controller.testResult.value;
                              if (result == null) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    _ProbeRow(
                                      label: 'Dart HTTP 链路',
                                      outcome: result.dart,
                                    ),
                                    AppStyle.vGap8,
                                    _ProbeRow(
                                      label: 'Rust livecore 链路',
                                      outcome: result.rust,
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.status,
    required this.isRefreshing,
    required this.onRedetect,
  });

  final ProxyEffectiveStatus status;
  final bool isRefreshing;
  final VoidCallback onRedetect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasPacOnly = status.mode == ProxyMode.system && !status.isProxying && status.pacUrl.isUsable;
    final bgColor = hasPacOnly || status.lastError.isUsable
        ? scheme.errorContainer.withValues(alpha: 0.65)
        : (status.isProxying ? scheme.primaryContainer.withValues(alpha: 0.65) : scheme.surfaceContainerHigh);
    final fgColor = hasPacOnly || status.lastError.isUsable
        ? scheme.onErrorContainer
        : (status.isProxying ? scheme.onPrimaryContainer : scheme.onSurface);

    final upstreamText = status.upstreamEndpoint?.displayLabel;

    return Container(
      padding: AppStyle.edgeInsetsA16,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: M3EShape.radiusLargeIncreased,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                status.isProxying ? Remix.shield_check_line : Remix.global_line,
                color: fgColor,
                size: 20,
              ),
              AppStyle.hGap8,
              Expanded(
                child: Text(
                  status.isProxying ? '代理已生效' : '当前为直连',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: fgColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (status.mode == ProxyMode.system)
                TextButton.icon(
                  onPressed: isRefreshing ? null : onRedetect,
                  icon: isRefreshing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(Remix.refresh_line, size: 16, color: fgColor),
                  label: Text('重新检测', style: TextStyle(color: fgColor)),
                ),
            ],
          ),
          AppStyle.vGap4,
          Text(
            upstreamText.isUsable
                ? upstreamText!
                : (status.mode == ProxyMode.system ? '未检测到可用的系统 HTTP/SOCKS5 代理' : '未使用代理服务器'),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: fgColor.withValues(alpha: 0.9),
              fontFeatures: kTabularFigures,
            ),
          ),
          if (status.usingSocks5Bridge) ...[
            AppStyle.vGap4,
            Text(
              '已自动启用本地 HTTP→SOCKS5 桥接（远程 DNS）',
              style: theme.textTheme.bodySmall?.copyWith(
                color: fgColor.withValues(alpha: 0.85),
              ),
            ),
          ],
          if (hasPacOnly) ...[
            AppStyle.vGap4,
            Text(
              '检测到系统仅配置了 PAC 脚本（${status.pacUrl.orPlaceholder()}），暂不支持执行 PAC，请在代理软件开启系统代理或改为自定义代理。',
              style: theme.textTheme.bodySmall?.copyWith(color: fgColor),
            ),
          ],
          if (status.lastError.isUsable) ...[
            AppStyle.vGap4,
            Text(
              status.lastError!,
              style: theme.textTheme.bodySmall?.copyWith(color: fgColor),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProbeRow extends StatelessWidget {
  const _ProbeRow({
    required this.label,
    required this.outcome,
  });

  final String label;
  final ProxyProbeOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = outcome.ok ? scheme.primary : scheme.error;
    final detail = outcome.ok ? '${(outcome.latencyMs ?? 0).humanizedCount()} ms' : outcome.error.orPlaceholder('失败');
    return Row(
      children: [
        Icon(
          outcome.ok ? Remix.checkbox_circle_line : Remix.close_circle_line,
          size: 18,
          color: color,
        ),
        AppStyle.hGap8,
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodyMedium,
          ),
        ),
        Flexible(
          child: Text(
            detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: theme.textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
              fontFeatures: outcome.ok ? kTabularFigures : null,
            ),
          ),
        ),
      ],
    );
  }
}
