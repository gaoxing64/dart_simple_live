import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/prism/app_dialogs.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/ui_essentials.dart';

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
    final scheme = context.colorScheme;
    final displayItemsCount = items.length;
    final displaySelectedCount = initialSelection.length;

    return PressSurface(
      fill: AppPalette.transparent,
      shape: AppShape.none,
      onPressed: () => _handleTap(context),
      child: ListRow(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        title: Text(
          title,
          style: AppTextStyle.subheadline.of(context).copyWith(
                color: scheme.onSurface,
              ),
        ),
        subtitle: subtitle == null
            ? null
            : Text(
                subtitle!,
                style: AppTextStyle.caption1.of(context).copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (displayItemsCount > 0)
              Text(
                '${displaySelectedCount.humanizedCount(locale: 'zh_CN')}/${displayItemsCount.humanizedCount(locale: 'zh_CN')}',
                style: AppTextStyle.footnote.of(context).copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: kTabularFigures,
                    ),
              ),
            AppStyle.hGap4,
            GlyphIcon(
              Glyphs.chevronForward,
              size: 16,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleTap(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    List<T> menuItems;
    List<T> menuInitialSelection;
    if (itemsProvider != null) {
      AppOverlay.showLoading();
      try {
        menuItems = await itemsProvider!();
        if (initialSelectionProvider != null) {
          menuInitialSelection = initialSelectionProvider!(menuItems);
        } else {
          menuInitialSelection = menuItems.toList();
        }
      } finally {
        await AppOverlay.dismissLoading();
      }
    } else {
      menuItems = items;
      menuInitialSelection = initialSelection;
    }

    if (menuItems.isEmpty) {
      return;
    }

    _openMenu(context.mounted ? context : AppRouter.context, menuItems, menuInitialSelection);
  }

  void _openMenu(
    BuildContext context,
    List<T> items,
    List<T> initialSelection,
  ) {
    final controller = _MenuCheckController<T>(initialSelection);

    AppDialogs.showAdaptiveSheet<void>(
      context: context,
      title: modalTitle?.tr ?? title.tr,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              children: [
                for (final item in items)
                  Obx(() {
                    final checked = controller.selectedItems.contains(item);
                    return Card(
                      fill: AppPalette.transparent,
                      radius: AppCorner.xl,
                      onPressed: () {
                        AppHaptics.selection();
                        controller.toggle(item);
                      },
                      child: ListRow(
                        leading: Checkbox(
                          value: checked,
                          onChanged: (_) {
                            AppHaptics.selection();
                            controller.toggle(item);
                          },
                        ),
                        title: Text(
                          itemToString(item),
                          style: AppTextStyle.subheadline.of(context),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  AppHaptics.light();
                  Navigator.of(context).pop();
                  onConfirm?.call(controller.selectedItems.toList());
                },
                child: Text(confirmText ?? '确定'.tr),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
