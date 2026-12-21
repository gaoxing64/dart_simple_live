import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';

class _MenuCheckController<T> extends GetxController {
  final RxList<T> selectedItems;

  _MenuCheckController(List<T> initial) : selectedItems = RxList<T>.from(initial);

  void toggle(T item) {
    if (selectedItems.contains(item)) {
      selectedItems.remove(item);
    } else {
      selectedItems.add(item);
    }
  }
}

class SettingsMenuCheck<T> extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<T> items;
  final List<T> initialSelection;
  final Future<List<T>> Function()? itemsProvider;
  final List<T> Function(List<T> providedItems)? initialSelectionProvider;
  final String Function(T item) itemToString;
  final Function(List<T> selectedItems)? onConfirm;
  final String? confirmText;
  final String? modalTitle;

  const SettingsMenuCheck({
    required this.title,
    required this.itemToString,
    this.items = const [],
    this.initialSelection = const [],
    this.itemsProvider,
    this.initialSelectionProvider,
    this.subtitle,
    this.onConfirm,
    this.confirmText,
    this.modalTitle,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final displayItemsCount = items.length;
    final displaySelectedCount = initialSelection.length;

    return ListTile(
      visualDensity: VisualDensity.compact,
      title: Text(
        title,
        style: theme.textTheme.bodyLarge,
      ),
      contentPadding: AppStyle.edgeInsetsL16.copyWith(right: 10),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (displayItemsCount > 0)
            Text(
              '${displaySelectedCount.humanizedCount(locale: 'zh_CN')}/${displayItemsCount.humanizedCount(locale: 'zh_CN')}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontFeatures: kTabularFigures,
              ),
            ),
          AppStyle.hGap4,
          Icon(
            Icons.chevron_right_rounded,
            color: scheme.onSurfaceVariant,
          ),
        ],
      ),
      onTap: _handleTap,
    );
  }

  Future<void> _handleTap() async {
    FocusManager.instance.primaryFocus?.unfocus();
    List<T> menuItems;
    List<T> menuInitialSelection;
    if (itemsProvider != null) {
      SmartDialog.showLoading(msg: "");
      try {
        menuItems = await itemsProvider!();
        if (initialSelectionProvider != null) {
          menuInitialSelection = initialSelectionProvider!(menuItems);
        } else {
          menuInitialSelection = menuItems.toList();
        }
      } finally {
        SmartDialog.dismiss();
      }
    } else {
      menuItems = items;
      menuInitialSelection = initialSelection;
    }

    if (menuItems.isEmpty) {
      return;
    }

    _openMenu(Get.context!, menuItems, menuInitialSelection);
  }

  void _openMenu(BuildContext context, List<T> items, List<T> initialSelection) {
    final controller = _MenuCheckController<T>(initialSelection);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (sheetContext) {
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.78,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        modalTitle?.tr ?? title.tr,
                        style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () {
                        M3EHaptics.light();
                        Get.back();
                        onConfirm?.call(controller.selectedItems.toList());
                      },
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: Text(confirmText ?? "确定".tr),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ...items.map((item) {
                        return Obx(() => CheckboxListTile(
                              shape: const RoundedRectangleBorder(borderRadius: M3EShape.radiusLarge),
                              value: controller.selectedItems.contains(item),
                              controlAffinity: ListTileControlAffinity.leading,
                              title: Text(
                                itemToString(item),
                                style: Theme.of(sheetContext).textTheme.bodyMedium,
                              ),
                              onChanged: (bool? selected) {
                                M3EHaptics.selection();
                                controller.toggle(item);
                              },
                            ));
                      }),
                      const BottomPadding(minimum: 12),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
