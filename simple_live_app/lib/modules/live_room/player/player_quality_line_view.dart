import 'package:livecore/livecore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/widgets/settings/settings_section_header.dart';

/// 清晰度与线路合并面板。
///
/// 两个分组共用同一套标题、分隔节奏和选项行结构。底部抽屉与桌面右侧面板
/// 只负责提供容器，不再各自拼装 [ListTile]、[RadioListTile] 与分隔线。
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

  /// 底部容器顶部分隔线、内容分隔线到标题都使用同一段留白。
  static const double sectionLead = 16;
  static const double rowHeight = 56;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scrollbar(
      child: ListView(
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
          Divider(
            key: sectionDividerKey,
            height: 1,
            thickness: 1,
            indent: 0,
            endIndent: 0,
            color: scheme.outlineVariant.withValues(alpha: 0.45),
          ),
          const SizedBox(height: sectionLead),
          const SettingsSectionHeader(
            "线路",
            key: lineHeaderKey,
            topPadding: 0,
          ),
          _buildLineGroup(context),
        ],
      ),
    );
  }

  Widget _buildQualityGroup(BuildContext context) {
    if (qualities.isEmpty) {
      return const _EmptySectionRow(label: "暂无可切换的清晰度");
    }
    return RadioGroup<int>(
      groupValue: currentQuality,
      onChanged: (value) async {
        if (value != null) await onQualitySelected(value);
      },
      child: Column(
        children: [
          for (var i = 0; i < qualities.length; i++)
            _OptionRow(
              key: ValueKey('quality-option-$i'),
              index: i,
              selected: currentQuality == i,
              label: qualities[i].quality,
              trailing: IconButton(
                tooltip: "复制直链",
                onPressed: () async {
                  await onCopyQualityUrl(i);
                },
                style: IconButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
                  minimumSize: const Size(40, 40),
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.copy_rounded, size: 20),
              ),
              onTap: () {
                onQualitySelected(i);
              },
            ),
        ],
      ),
    );
  }

  Widget _buildLineGroup(BuildContext context) {
    if (playUrls.isEmpty) {
      return const _EmptySectionRow(label: "暂无可切换的线路");
    }
    return RadioGroup<int>(
      groupValue: currentLineIndex,
      onChanged: (value) {
        if (value != null) onLineSelected(value);
      },
      child: Column(
        children: [
          for (var i = 0; i < playUrls.length; i++)
            _OptionRow(
              key: ValueKey('line-option-$i'),
              index: i,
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
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    super.key,
    required this.index,
    required this.selected,
    required this.label,
    required this.trailing,
    required this.onTap,
  });

  final int index;
  final bool selected;
  final String label;
  final Widget trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? scheme.secondaryContainer.withValues(alpha: 0.5) : Colors.transparent,
        borderRadius: M3EShape.radiusLarge,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: M3EShape.radiusLarge,
          hoverColor: scheme.onSurface.withValues(alpha: 0.06),
          splashColor: scheme.primary.withValues(alpha: 0.12),
          highlightColor: scheme.onSurface.withValues(alpha: 0.04),
          child: SizedBox(
            height: PlayerQualityLineView.rowHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Radio<int>(value: index),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: selected ? scheme.onSecondaryContainer : scheme.onSurface,
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final normalized = label.trim().isEmpty ? "未知" : label.trim();
    return SizedBox(
      width: 48,
      height: 28,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected ? scheme.onSecondaryContainer.withValues(alpha: 0.12) : scheme.surfaceContainerHighest,
          borderRadius: M3EShape.radiusFull,
        ),
        child: Center(
          child: Text(
            normalized,
            maxLines: 1,
            style: theme.textTheme.labelSmall?.copyWith(
              color: selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      constraints: const BoxConstraints(minHeight: PlayerQualityLineView.rowHeight),
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh.withValues(alpha: 0.6),
        borderRadius: M3EShape.radiusLarge,
      ),
      child: Text(
        label,
        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      ),
    );
  }
}
