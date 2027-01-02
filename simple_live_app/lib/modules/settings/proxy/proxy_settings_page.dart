import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/modules/settings/proxy/proxy_settings_controller.dart';
import 'package:simple_live_app/services/proxy/proxy_models.dart';
import 'package:simple_live_app/services/proxy/proxy_service.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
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
      child: PrismPageScaffold(
        title: '网络代理',
        body: ListView(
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
                            () => Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('服务器地址', style: AppTextStyle.caption1.of(context)),
                                AppStyle.vGap4,
                                TextField(
                                  controller: controller.hostController,
                                  keyboardType: TextInputType.url,
                                  autofillHints: const [AutofillHints.url],
                                  textInputAction: TextInputAction.next,
                                  autocorrect: false,
                                  decoration: InputDecoration(
                                    hintText: '例如 127.0.0.1',
                                    errorText: controller.hostError.value,
                                    prefixIcon: const Icon(Remix.server_line),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          AppStyle.vGap12,
                          Obx(
                            () => Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('端口', style: AppTextStyle.caption1.of(context)),
                                AppStyle.vGap4,
                                TextField(
                                  controller: controller.portController,
                                  keyboardType: TextInputType.number,
                                  textInputAction: TextInputAction.next,
                                  autocorrect: false,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                    LengthLimitingTextInputFormatter(5),
                                  ],
                                  decoration: InputDecoration(
                                    hintText: '1–65535',
                                    errorText: controller.portError.value,
                                    prefixIcon: const Icon(Remix.route_line),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          AppStyle.vGap12,
                          AutofillGroup(
                            onDisposeAction: AutofillContextAction.cancel,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text('用户名（可选）', style: AppTextStyle.caption1.of(context)),
                                AppStyle.vGap4,
                                TextField(
                                  controller: controller.usernameController,
                                  keyboardType: TextInputType.text,
                                  autofillHints: const [AutofillHints.username],
                                  textInputAction: TextInputAction.next,
                                  autocorrect: false,
                                  decoration: const InputDecoration(
                                    hintText: '用户名（可选）',
                                    prefixIcon: Icon(Remix.user_3_line),
                                  ),
                                ),
                                AppStyle.vGap12,
                                Text('密码（可选）', style: AppTextStyle.caption1.of(context)),
                                AppStyle.vGap4,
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
                                      hintText: '密码（可选）',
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
                            () => FilledButton(
                              onPressed: controller.isSaving.value ? null : controller.saveAndApplyCustom,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  controller.isSaving.value
                                      ? const ActivityIndicator(size: 16)
                                      : const Icon(Remix.check_line, size: 18),
                                  const SizedBox(width: 6),
                                  const Text('保存并应用'),
                                ],
                              ),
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
                            style: AppTextStyle.footnote.of(context).copyWith(
                                  color: context.colorScheme.onSurfaceVariant,
                                ),
                          ),
                          AppStyle.vGap12,
                          Text('额外直连域名或 IP（可选）', style: AppTextStyle.caption1.of(context)),
                          AppStyle.vGap4,
                          TextField(
                            controller: controller.bypassController,
                            maxLines: 3,
                            minLines: 2,
                            autocorrect: false,
                            decoration: const InputDecoration(
                              hintText: '多个规则用逗号、分号或换行分隔，例如 *.internal.test, 10.20.*',
                            ),
                          ),
                          AppStyle.vGap12,
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: controller.saveBypassRules,
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Remix.save_line, size: 18),
                                  SizedBox(width: 6),
                                  Text('保存绕过规则'),
                                ],
                              ),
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
                            () => TextButton(
                              onPressed: controller.isTesting.value ? null : controller.runConnectivityTest,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  controller.isTesting.value
                                      ? const ActivityIndicator(size: 16)
                                      : const Icon(Remix.pulse_line, size: 18),
                                  const SizedBox(width: 6),
                                  const Flexible(
                                    child: Text(
                                      '测试代理连通性（Twitch）',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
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
    final scheme = context.colorScheme;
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
        borderRadius: BorderRadius.circular(AppCorner.lg),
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
                  style: AppTextStyle.subheadline.of(context, emphasized: true).copyWith(
                        color: fgColor,
                      ),
                ),
              ),
              if (status.mode == ProxyMode.system)
                PressSurface(
                  fill: AppPalette.transparent,
                  shape: AppShape.full,
                  onPressed: isRefreshing ? null : onRedetect,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        isRefreshing
                            ? const ActivityIndicator(size: 14)
                            : Icon(Remix.refresh_line, size: 16, color: fgColor),
                        const SizedBox(width: 4),
                        Text('重新检测', style: TextStyle(color: fgColor, fontSize: 13)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          AppStyle.vGap4,
          Text(
            upstreamText.isUsable
                ? upstreamText!
                : (status.mode == ProxyMode.system ? '未检测到可用的系统 HTTP/SOCKS5 代理' : '未使用代理服务器'),
            style: AppTextStyle.subheadline.of(context).copyWith(
                  color: fgColor.withValues(alpha: 0.9),
                  fontFeatures: kTabularFigures,
                ),
          ),
          if (status.usingSocks5Bridge) ...[
            AppStyle.vGap4,
            Text(
              '已自动启用本地 HTTP→SOCKS5 桥接（远程 DNS）',
              style: AppTextStyle.footnote.of(context).copyWith(
                    color: fgColor.withValues(alpha: 0.85),
                  ),
            ),
          ],
          if (hasPacOnly) ...[
            AppStyle.vGap4,
            Text(
              '检测到系统仅配置了 PAC 脚本（${status.pacUrl.orPlaceholder()}），暂不支持执行 PAC，请在代理软件开启系统代理或改为自定义代理。',
              style: AppTextStyle.footnote.of(context).copyWith(color: fgColor),
            ),
          ],
          if (status.lastError.isUsable) ...[
            AppStyle.vGap4,
            Text(
              status.lastError!,
              style: AppTextStyle.footnote.of(context).copyWith(color: fgColor),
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
    final scheme = context.colorScheme;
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
            style: AppTextStyle.subheadline.of(context),
          ),
        ),
        Flexible(
          child: Text(
            detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: AppTextStyle.footnote.of(context).copyWith(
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
