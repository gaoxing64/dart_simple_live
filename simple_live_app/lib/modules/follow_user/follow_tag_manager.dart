import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/controller/base_controller.dart';
import 'package:simple_live_app/app/event_bus.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/prism/app_icons.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/models/db/follow_user_tag.dart';
import 'package:simple_live_app/modules/follow_user/follow_user_controller.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/widgets/bottom_padding.dart';
import 'package:simple_live_app/widgets/ui/secondary_tap_region.dart';

/// 分组管理：关注设置页与关注页顶栏共用同一个 bottom sheet。
class FollowTagManagerController extends BaseController {
  // 用户自定义分组
  RxList<FollowUserTag> userTagList = <FollowUserTag>[].obs;

  /// 共享实例：顶栏开 sheet、卡片头部长按改名都复用同一份状态。
  static FollowTagManagerController get shared => Get.isRegistered<FollowTagManagerController>()
      ? Get.find<FollowTagManagerController>()
      : Get.put(FollowTagManagerController());

  @override
  void onInit() {
    updateTagList();
    super.onInit();
  }

  // 分组管理
  void updateTagList() {
    userTagList.assignAll(FollowService.instance.followTagList);
    // 修改tag 通知 follo_user_controller 数据更新
    EventBus.instance.emit(Constant.kUpdateFollow, 0);
  }

  Future removeTag(FollowUserTag tag) async {
    await FollowService.instance.removeFollowUserTag(tag);
    updateTagList();
    Log.i('删除tag${tag.tag}');
  }

  void addTag(String tag) async {
    // 内置标签名是保留字：分组按名字分桶、「全部」是哨兵，撞名会让界面与语义打架
    if (FollowUserController.isReservedTagName(tag)) {
      AppOverlay.showToast("「$tag」是内置分组名，不能占用");
      return;
    }
    await FollowService.instance.addFollowUserTag(tag);
    updateTagList();
  }

  Future<void> updateTag(FollowUserTag followUserTag) async {
    await FollowService.instance.updateFollowUserTag(followUserTag);
  }

  void updateTagName(FollowUserTag followUserTag, String newTagName) {
    // 未操作
    if (followUserTag.tag == newTagName) {
      return;
    }
    // 内置标签名是保留字
    if (FollowUserController.isReservedTagName(newTagName)) {
      AppOverlay.showToast("「$newTagName」是内置分组名，不能占用");
      return;
    }
    // 避免重名
    if (userTagList.any((item) => item.tag == newTagName)) {
      AppOverlay.showToast("分组名重复，修改失败");
      return;
    }
    FollowService.instance.updateTagName(followUserTag, newTagName);
    AppOverlay.showToast("分组名修改成功");
    updateTagList();
  }

  void updateTagOrder(int oldIndex, int newIndex) {
    FollowService.instance.reorderFollowTag(oldIndex, newIndex);
    updateTagList();
  }

  // 分组管理弹窗
  void showTagsManager() {
    Utils.showBottomSheet(
      title: '分组管理',
      child: Builder(
        builder: (context) {
          final scheme = context.colorScheme;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                child: Card(
                  fill: scheme.surfaceContainerHigh,
                  radius: AppCorner.md,
                  onPressed: () {
                    AppHaptics.selection();
                    editTagDialog("新建分组");
                  },
                  child: ListRow(
                    leading: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(AppCorner.sm),
                      ),
                      child: Icon(
                        AppIcons.addRounded,
                        size: 20,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    title: const Text(
                      "新建分组",
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                    subtitle: Text(
                      "长按或右键分组名称可重命名，拖动右侧手柄调序",
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
              // 列表内容
              Expanded(
                child: Obx(() {
                  if (userTagList.isEmpty) {
                    return Center(
                      child: Text(
                        "暂无自定义分组",
                        style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    );
                  }
                  return ReorderableList(
                    padding: EdgeInsets.only(
                      bottom: BottomPadding.of(context, minimum: 12),
                    ),
                    itemCount: userTagList.length,
                    proxyDecorator: (child, index, animation) => child,
                    itemBuilder: (context, index) {
                      final item = userTagList[index];
                      return ListRow(
                        key: ValueKey(item.id),
                        title: SecondaryTapRegion(
                          onSecondaryTap: () => editTagDialog("重命名分组", followUserTag: item),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(item.tag),
                            ),
                            onLongPress: () {
                              AppHaptics.selection();
                              editTagDialog("重命名分组", followUserTag: item);
                            },
                          ),
                        ),
                        leading: IconButton(
                          tooltip: "删除分组",
                          icon: Icon(
                            AppIcons.deleteOutlineRounded,
                            color: scheme.onSurfaceVariant,
                          ),
                          onPressed: () {
                            AppHaptics.selection();
                            removeTag(item);
                          },
                        ),
                        trailing: ReorderDragStartListener(
                          index: index,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
                            child: Icon(
                              AppIcons.dragHandleRounded,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      );
                    },
                    onReorder: (int oldIndex, int newIndex) {
                      final adjusted = newIndex > oldIndex ? newIndex - 1 : newIndex;
                      AppHaptics.selection();
                      updateTagOrder(oldIndex, adjusted);
                    },
                  );
                }),
              ),
            ],
          );
        },
      ),
    );
  }

  void editTagDialog(String title, {FollowUserTag? followUserTag}) {
    final TextEditingController tagEditController = TextEditingController(text: followUserTag?.tag);
    final bool upMode = title == "新建分组";
    final ctx = AppRouter.context;

    showFloatingDialog<void>(
      context: ctx,
      child: Builder(
        builder: (dialogContext) {
          void submit() {
            final value = tagEditController.text.trim();
            if (value.isEmpty) {
              AppOverlay.showToast("请输入分组名称");
              return;
            }
            upMode ? addTag(value) : updateTagName(followUserTag!, value);
            Navigator.of(dialogContext).pop();
          }

          return AlertDialog(
            title: title,
            hasFields: true,
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: submit,
                child: const Text('确定'),
              ),
            ],
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: TextField(
                controller: tagEditController,
                autofocus: true,
                autocorrect: false,
                textInputAction: TextInputAction.done,
                minLines: 1,
                maxLines: 1,
                decoration: const InputDecoration(
                  hintText: '输入分组名称',
                ),
                onSubmitted: (_) => submit(),
              ),
            ),
          );
        },
      ),
    ).whenComplete(tagEditController.dispose);
  }
}

/// 打开分组管理 bottom sheet（关注页顶栏 / 关注设置页共用入口）。
void showFollowTagManagerSheet() => FollowTagManagerController.shared.showTagsManager();
