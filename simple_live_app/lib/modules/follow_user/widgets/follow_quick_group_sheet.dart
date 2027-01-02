import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/models/db/follow_user_tag.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/filter_button.dart';
import 'package:simple_live_app/widgets/net_image.dart';

class FollowQuickGroupSheet extends StatefulWidget {
  final List<FollowUser> selected;
  final List<FollowUserTag> existingTags;
  final FollowUserTag ungroupTag;
  final Future<bool> Function(String name) onCreate;
  final Future<void> Function(FollowUserTag tag) onMoveTo;

  const FollowQuickGroupSheet({
    required this.selected,
    required this.existingTags,
    required this.ungroupTag,
    required this.onCreate,
    required this.onMoveTo,
    super.key,
  });

  @override
  State<FollowQuickGroupSheet> createState() => _FollowQuickGroupSheetState();
}

class _FollowQuickGroupSheetState extends State<FollowQuickGroupSheet> {
  final _nameController = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_busy) return;
    setState(() => _busy = true);
    var ok = false;
    try {
      ok = await widget.onCreate(_nameController.text);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (ok && mounted) Navigator.of(context).pop();
  }

  Future<void> _moveTo(FollowUserTag tag) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onMoveTo(tag);
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final n = widget.selected.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Padding(
              padding: AppStyle.edgeInsetsA16.copyWith(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '分组名称',
                    style: AppTextStyle.caption1.of(context, emphasized: true).copyWith(color: scheme.onSurfaceVariant),
                  ),
                  AppStyle.vGap8,
                  TextField(
                    key: const Key('quick-group-name-field'),
                    controller: _nameController,
                    autofocus: true,
                    autocorrect: false,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _create(),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: scheme.surfaceContainerHighest,
                      hintText: '例如：CS解说',
                      prefixIcon: const Icon(Remix.folder_3_line, size: 18),
                      border: const AppInputBorder(
                        borderSide: BorderSide.none,
                        borderRadius: AppRadius.md,
                      ),
                      enabledBorder: const AppInputBorder(
                        borderSide: BorderSide.none,
                        borderRadius: AppRadius.md,
                      ),
                      focusedBorder: AppInputBorder(
                        borderSide: BorderSide(color: scheme.primary, width: 1.5),
                        borderRadius: AppRadius.md,
                      ),
                    ),
                  ),
                  AppStyle.vGap12,
                  Row(
                    children: [
                      _AvatarPreview(users: widget.selected),
                      AppStyle.hGap8,
                      Expanded(
                        child: Text(
                          "将已选的 ${n.humanizedCount(locale: 'zh_CN')} 位主播加入该分组，原分组中的成员不受影响",
                          style: AppTextStyle.caption1.of(context).copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                    ],
                  ),
                  AppStyle.vGap12,
                  Text(
                    '或加入已有分组',
                    style: AppTextStyle.caption1.of(context).copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                  AppStyle.vGap8,
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      for (final t in widget.existingTags)
                        FilterButton(
                          text: t.tag,
                          onTap: () => _moveTo(t),
                        ),
                      FilterButton(
                        text: '移出所有分组',
                        onTap: () => _moveTo(widget.ungroupTag),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: AppStyle.edgeInsetsA16.copyWith(top: 0, bottom: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('取消'),
              ),
              AppStyle.hGap8,
              FilledButton(
                onPressed: _busy ? null : _create,
                child: const Text('创建分组'),
              ),
            ],
          ),
        ),
        const BottomPadding(minimum: 12),
      ],
    );
  }
}

class _AvatarPreview extends StatelessWidget {
  final List<FollowUser> users;
  const _AvatarPreview({required this.users});

  static const double _size = 22;
  static const double _step = 16;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final shown = users.take(4).toList();
    return SizedBox(
      height: _size,
      width: _size + _step * (shown.length - 1),
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: i * _step,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: scheme.surface, width: 2),
                ),
                child: NetImage(
                  shown[i].face,
                  width: _size,
                  height: _size,
                  borderRadius: _size / 2,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
