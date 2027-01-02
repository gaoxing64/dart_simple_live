import 'package:flutter/widgets.dart';
import 'package:livecore/livecore.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';

/// 清晰度与线路合并面板。
class PlayerQualityLineView extends StatelessWidget {
  const PlayerQualityLineView({
    super.key,
    required this.qualities,
    required this.currentQuality,
    required this.onQualitySelected,
    required this.onCopyQualityUrl,
    required this.playUrls,
    required this.lineKindLabels,
    required this.currentLineIndex,
    required this.onLineSelected,
  });

  final List<LivePlayQuality> qualities;
  final int currentQuality;
  final Future<void> Function(int index) onQualitySelected;
  final Future<void> Function(int index) onCopyQualityUrl;
  final List<String> playUrls;
  final List<String> lineKindLabels;
  final int currentLineIndex;
  final ValueChanged<int> onLineSelected;

  static const Key qualityHeaderKey = ValueKey('quality-line-quality-header');
  static const Key lineHeaderKey = ValueKey('quality-line-line-header');
  static const Key sectionDividerKey = ValueKey('quality-line-section-divider');

  static const double sectionLead = 16;
  static const double rowHeight = 56;

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const ValueKey('quality-line-list'),
      padding: const EdgeInsets.fromLTRB(16, sectionLead, 16, 24),
      children: [
        const SettingsSectionHeader(
          "清晰度",
          key: qualityHeaderKey,
          topPadding: 0,
        ),
        _buildQualityGroup(context),
        const SizedBox(height: 12),
        const Divider(
          key: sectionDividerKey,
          height: 1,
        ),
        const SizedBox(height: sectionLead),
        const SettingsSectionHeader(
          "线路",
          key: lineHeaderKey,
          topPadding: 0,
        ),
        _buildLineGroup(context),
      ],
    );
  }

  Widget _buildQualityGroup(BuildContext context) {
    if (qualities.isEmpty) {
      return const _EmptySectionRow(label: "暂无可切换的清晰度");
    }
    return Column(
      children: [
        for (var i = 0; i < qualities.length; i++)
          _OptionRow(
            key: ValueKey('quality-option-$i'),
            selected: currentQuality == i,
            label: qualities[i].quality,
            trailing: IconButton(
              tooltip: "复制直链",
              onPressed: () async {
                await onCopyQualityUrl(i);
              },
              icon: Icon(AppIcons.copyRounded, size: 20, color: context.colorScheme.onSurfaceVariant),
            ),
            onTap: () => onQualitySelected(i),
          ),
      ],
    );
  }

  Widget _buildLineGroup(BuildContext context) {
    if (playUrls.isEmpty) {
      return const _EmptySectionRow(label: "暂无可切换的线路");
    }
    return Column(
      children: [
        for (var i = 0; i < playUrls.length; i++)
          _OptionRow(
            key: ValueKey('line-option-$i'),
            selected: currentLineIndex == i,
            label: "线路${i + 1}",
            trailing: _LineKindBadge(
              key: ValueKey('line-kind-$i'),
              label: i < lineKindLabels.length ? lineKindLabels[i] : "",
              selected: currentLineIndex == i,
            ),
            onTap: () => onLineSelected(i),
          ),
      ],
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    super.key,
    required this.selected,
    required this.label,
    required this.trailing,
    required this.onTap,
  });

  final bool selected;
  final String label;
  final Widget trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: PressSurface(
        fill: selected ? scheme.secondaryContainer.withValues(alpha: 0.5) : AppPalette.transparent,
        shape: AppShape.all(AppCorner.md),
        onPressed: onTap,
        child: SizedBox(
          height: PlayerQualityLineView.rowHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Checkbox(
                  value: selected,
                  onChanged: null,
                  isCircle: true,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.body.of(context, emphasized: selected).copyWith(
                          color: selected ? scheme.onSecondaryContainer : scheme.onSurface,
                        ),
                  ),
                ),
                const SizedBox(width: 8),
                trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LineKindBadge extends StatelessWidget {
  const _LineKindBadge({
    super.key,
    required this.label,
    required this.selected,
  });

  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final normalized = label.trim().isEmpty ? "未知" : label.trim();
    return SizedBox(
      width: 48,
      height: 28,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected ? scheme.onSecondaryContainer.withValues(alpha: 0.12) : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AppCorner.full),
        ),
        child: Center(
          child: Text(
            normalized,
            maxLines: 1,
            style: AppTextStyle.caption1.of(context, emphasized: true).copyWith(
                  color: selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant,
                ),
          ),
        ),
      ),
    );
  }
}

class _EmptySectionRow extends StatelessWidget {
  const _EmptySectionRow({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Container(
      constraints: const BoxConstraints(minHeight: PlayerQualityLineView.rowHeight),
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(AppCorner.md),
      ),
      child: Text(
        label,
        style: AppTextStyle.subheadline.of(context).copyWith(color: scheme.onSurfaceVariant),
      ),
    );
  }
}
