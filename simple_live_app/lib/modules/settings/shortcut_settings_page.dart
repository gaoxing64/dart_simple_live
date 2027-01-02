/// 「键盘控制」设置页：总开关 + 一张「自定义键位」卡（开关 + 键位列表）。
///
/// 三层结构（自上而下）：
/// 1. **启用键盘控制** —— 总开关，独占一行。关掉后播放器不再消费任何按键，
///    按钮 Tooltip 上的键帽也一并隐藏。
/// 2. **自定义键位** —— 卡片里的第一行。关掉时所有动作走默认值，并收起下面的键位
///    列表；覆盖表**原样保留**，重新打开就回来。
/// 3. **键位列表** —— 同一张卡的下半截。每个动作一行，可改键、可单独恢复默认、
///    可「不设置」。
///
/// 页内不写任何键位规则：默认值、匹配、冲突判定、编解码全在 `shortcut_binding.dart`，
/// 读写走 `AppSettingsController`。这一层只负责「显示当前生效的那份」与「把用户
/// 的意图转成一次 setter 调用」。
library;

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/models/shortcut_binding.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/prism_page_scaffold.dart';
import 'package:simple_live_app/widgets/settings/settings_card.dart';
import 'package:simple_live_app/widgets/settings/settings_switch.dart';
import 'package:simple_live_app/widgets/settings/shortcut_capture_dialog.dart';

class ShortcutSettingsPage extends StatelessWidget {
  const ShortcutSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PrismPageScaffold(
      title: "键盘控制",
      body: ListView(
        padding: AppStyle.edgeInsetsA12.copyWith(
          bottom: BottomPadding.of(context, minimum: 16),
        ),
        children: [
          SettingsCard(
            child: Obx(
              () => SettingsSwitch(
                title: "启用键盘控制",
                subtitle: "关闭后播放器不再响应任何按键，按钮提示里的按键一并隐藏"
                    "（Esc 关弹窗/退全屏不受影响）",
                value: AppSettingsController.instance.keyboardControl.value,
                onChanged: AppSettingsController.instance.setKeyboardControl,
              ),
            ),
          ),
          AppStyle.vGap12,
          // 自定义开关与它控制的键位列表放在**同一张卡**里：这个开关不是一条独立
          // 设置，它就是这个区块的入口，拆成两张卡会让「我到底在开什么」变模糊。
          // 关掉自定义时列表整块收起（恢复默认 ↺ 跟着藏），卡片只剩开关一行——
          // 覆盖表还留着，想清掉它得先打开自定义，这个顺序本身就是一种确认。
          // 分隔线也收进条件里，否则关掉后会剩一条悬在卡片底部的横线。
          Obx(() {
            final settings = AppSettingsController.instance;
            final custom = settings.shortcutCustom.value;
            return SettingsCard(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SettingsSwitch(
                    title: "自定义键位",
                    subtitle: "关闭时全部使用默认键位，自定义过的按键仍会保留",
                    value: custom,
                    onChanged: settings.setShortcutCustom,
                  ),
                  if (custom) ...[
                    AppStyle.divider,
                    const _ShortcutListBody(),
                  ],
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

/// 卡片里的下半截：折叠表头 + 动作行列表。
///
/// 只负责内容、**不套 `SettingsCard`**：底纹由调用方（「自定义键位」那一段）统一
/// 持有，否则开关与列表各裹一层，正是要避免的「看不出谁管谁」。
class _ShortcutListBody extends StatefulWidget {
  const _ShortcutListBody();

  @override
  State<_ShortcutListBody> createState() => _ShortcutListBodyState();
}

class _ShortcutListBodyState extends State<_ShortcutListBody> {
  /// 折叠状态是会话内的，不落盘：它不是用户偏好，只是这一次浏览的临时姿态。
  bool _collapsed = false;

  Future<void> _edit(PlayerShortcut action) async {
    final settings = AppSettingsController.instance;
    final result = await showShortcutCaptureDialog(
      title: shortcutActionTitle(action),
      current: settings.bindingFor(action),
      defaultBinding: kDefaultShortcuts[action],
    );
    if (result.isCancelled) {
      return;
    }
    if (result.toDefault) {
      settings.resetShortcut(action);
      return;
    }
    if (result.unset) {
      settings.setShortcut(action, null);
      return;
    }
    final binding = result.binding!;
    // 冲突要在这里挡：让两个动作共用一个键，按下时 matchShortcut 只会命中
    // resolveEffectiveShortcuts 里靠前的那个，另一个静默失效——用户看到的就是
    // 「我明明配了却没反应」。
    final conflict = conflictShortcut(
      settings.effectiveShortcuts,
      binding,
      action,
    );
    if (conflict != null) {
      AppOverlay.showToast(
        "已被「${shortcutActionTitle(conflict)}」占用，请先修改那一项",
      );
      return;
    }
    settings.setShortcut(action, binding);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _collapsed = !_collapsed),
          child: Padding(
            padding: AppStyle.edgeInsetsA12,
            child: Row(
              children: [
                Icon(
                  AppIcons.keyboard,
                  size: 20,
                  color: scheme.onSurfaceVariant,
                ),
                AppStyle.hGap8,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("键位列表", style: AppTextStyle.subheadline.of(context, emphasized: true)),
                      Text(
                        "直播画面获得焦点时生效",
                        style: AppTextStyle.footnote.of(context).copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: "全部恢复默认",
                  onPressed: () {
                    final settings = AppSettingsController.instance;
                    if (settings.shortcutOverrides.value.isEmpty) {
                      AppOverlay.showToast("已经是默认键位了");
                      return;
                    }
                    settings.resetAllShortcuts();
                    AppOverlay.showToast("已恢复默认键位");
                  },
                  icon: const Icon(AppIcons.restore, size: 20),
                ),
                AnimatedRotation(
                  turns: _collapsed ? 0 : 0.5,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(AppIcons.expandMore, size: 20),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          alignment: Alignment.topCenter,
          child: _collapsed
              ? const SizedBox(width: double.infinity)
              : Obx(() {
                  final effective = AppSettingsController.instance.effectiveShortcuts;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final (i, action) in kShortcutOrder.indexed) ...[
                        if (i > 0) AppStyle.divider,
                        _buildRow(context, action, effective[action]),
                      ],
                    ],
                  );
                }),
        ),
      ],
    );
  }

  Widget _buildRow(
    BuildContext context,
    PlayerShortcut action,
    ShortcutBinding? binding,
  ) {
    final scheme = context.colorScheme;
    return PressSurface(
      fill: AppPalette.transparent,
      shape: AppShape.none,
      onPressed: () => _edit(action),
      child: ListRow(
        padding: AppStyle.edgeInsetsL16.copyWith(right: 8, top: 10, bottom: 10),
        title: Text(
          shortcutActionTitle(action),
          style: AppTextStyle.body.of(context).copyWith(
                color: binding == null ? scheme.onSurfaceVariant.withValues(alpha: 0.5) : null,
              ),
        ),
        subtitle: Align(
          alignment: Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.only(top: 4),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: binding == null ? scheme.surfaceContainerHigh : scheme.secondaryContainer.withValues(alpha: 0.75),
              borderRadius: BorderRadius.circular(AppCorner.sm),
              border: Border.all(
                color: binding == null
                    ? scheme.outlineVariant.withValues(alpha: 0.4)
                    : scheme.secondary.withValues(alpha: 0.25),
              ),
            ),
            child: Text(
              binding == null ? "未设置" : shortcutBindingLabel(binding),
              style: AppTextStyle.caption1.of(context).copyWith(
                    color: binding == null ? scheme.onSurfaceVariant : scheme.onSecondaryContainer,
                    fontWeight: binding == null ? FontWeight.w400 : FontWeight.w600,
                    fontFeatures: kTabularFigures,
                  ),
            ),
          ),
        ),
        trailing: IconButton(
          tooltip: "修改按键",
          onPressed: () => _edit(action),
          icon: Icon(
            AppIcons.editOutlined,
            size: 18,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
