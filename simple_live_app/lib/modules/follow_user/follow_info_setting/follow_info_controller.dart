import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/controller/base_controller.dart';
import 'package:simple_live_app/app/event_bus.dart';
import 'package:simple_live_app/app/prism/app_overlay.dart';
import 'package:simple_live_app/app/prism/app_router.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/app/utils/url_parse.dart';
import 'package:simple_live_app/app/utils/watch_history_stats.dart';
import 'package:simple_live_app/models/db/follow_user.dart' show FollowUser;
import 'package:simple_live_app/models/db/follow_user_tag.dart';
import 'package:simple_live_app/models/db/history.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/history_service.dart';
import 'package:livecore/livecore.dart';

class FollowInfoController extends BasePageController<FollowUser> {
  final Rxn<FollowUser> followUser = Rxn<FollowUser>();
  final Rxn<History> watchHistory = Rxn<History>();
  final RxList<int> watchYears = <int>[].obs;
  late final RxInt selectedWatchYear = DateTime.now().year.obs;
  final RxnString selectedWatchDateKey = RxnString();
  final RxBool isFollowed = false.obs;
  StreamSubscription<dynamic>? _followUpdateSub;

  // 所属分组候选：用户自定义分组（多选 chips）
  final RxList<FollowUserTag> tagOptions = <FollowUserTag>[].obs;

  // 当前关注勾选着的分组名（多归属：可以同时属于多个分组）
  final RxSet<String> checkedTags = <String>{}.obs;

  // 平台迁移预留：列出除当前平台外的其余平台
  final RxList<Site> migrationSites = <Site>[].obs;

  // 平台迁移：输入链接
  final TextEditingController migrationUrlController = TextEditingController();

  @override
  void onInit() {
    super.onInit();
    // 读取传入的 FollowUser
    final args = AppRouter.currentArguments ?? Get.arguments;
    if (args is FollowUser) {
      followUser.value = args;
    } else if (args is Map && args['follow'] is FollowUser) {
      followUser.value = args['follow'] as FollowUser;
    }
    final current = followUser.value;
    isFollowed.value = current != null && FollowService.instance.getFollowExist(current.id);

    _initTagOptions();
    _initMigrationSites();
    loadWatchHistory();
    _followUpdateSub = EventBus.instance.listen(Constant.kUpdateFollow, (data) {
      final currentId = followUser.value?.id;
      if (currentId == null) return;
      if (data is History && data.id == currentId) {
        loadWatchHistory();
      } else if (data == currentId || data == 0) {
        loadWatchHistory();
      }
    });
  }

  void selectWatchYear(int year) {
    if (selectedWatchYear.value == year) return;
    selectedWatchYear.value = year;
    final selected = selectedWatchDateKey.value;
    if (selected != null && !selected.startsWith('$year-')) {
      selectedWatchDateKey.value = null;
    }
  }

  void toggleWatchDate(String dateKey) {
    if (selectedWatchDateKey.value == dateKey) {
      selectedWatchDateKey.value = null;
      return;
    }
    if (dateKey.length >= 4) {
      final year = int.tryParse(dateKey.substring(0, 4));
      if (year != null && year != selectedWatchYear.value && watchYears.contains(year)) {
        selectedWatchYear.value = year;
      }
    }
    selectedWatchDateKey.value = dateKey;
  }

  void clearSelectedWatchDate() {
    selectedWatchDateKey.value = null;
  }

  void loadWatchHistory() {
    final current = followUser.value;
    if (current == null) {
      watchHistory.value = null;
      watchYears.assignAll([DateTime.now().year]);
      selectedWatchDateKey.value = null;
      return;
    }
    final history = HistoryService.instance.getHistory(current.id);
    watchHistory.value = history;
    final years = <int>{DateTime.now().year};
    final keys = <String>{
      ...?history?.dailyWatchSeconds.keys,
      ...?history?.dailyWatchSessions.keys,
    };
    for (final key in keys) {
      if (key.length < 4) continue;
      final year = int.tryParse(key.substring(0, 4));
      if (year != null) years.add(year);
    }
    final sorted = years.toList()..sort((a, b) => b.compareTo(a));
    watchYears.assignAll(sorted);
    if (!sorted.contains(selectedWatchYear.value)) {
      selectedWatchYear.value = sorted.first;
      selectedWatchDateKey.value = null;
    }
  }

  @override
  void onClose() {
    _followUpdateSub?.cancel();
    _followUpdateSub = null;
    migrationUrlController.dispose();
    super.onClose();
  }

  void _initTagOptions() {
    tagOptions.assignAll(FollowService.instance.followTagList);

    // 勾选态直接取归属真源（成员表 `FollowUserTag.userId`），不能拿任何
    // 单一分组的「主归属」当勾选依据（多归属下一个人可以同时在多个分组）。
    final current = followUser.value;
    checkedTags.assignAll(
      current == null ? const <String>[] : FollowService.instance.userTagNamesOf(current.id),
    );
  }

  void _initMigrationSites() {
    final current = followUser.value;
    if (current == null) {
      migrationSites.clear();
      return;
    }
    final List<Site> all = Sites.supportSites;
    migrationSites.assignAll(
      all.where((s) => s.id != current.siteId).toList(),
    );
  }

  /// 勾选/取消一个分组：多归属下这是「加入/移出该分组」，不动其他分组。
  /// 批量结束后只重排一次（`addUserToTag` 内部不排，见其注释）。
  Future<void> toggleTag(String name) async {
    final current = followUser.value;
    if (current == null) return;
    if (checkedTags.contains(name)) {
      checkedTags.remove(name);
      await FollowService.instance.removeUserFromTag(current, name);
    } else {
      checkedTags.add(name);
      await FollowService.instance.addUserToTag(current, name);
    }
    FollowService.instance.liveListSort();
    followUser.refresh();
  }

  Future<void> updateRemark(String newRemark) async {
    final current = followUser.value;
    if (current == null) return;
    current.remark = newRemark;
    await FollowService.instance.addFollow(current);
    followUser.refresh();
  }

  /// 开启/关闭「显示为昵称」：开启时备注替换主播原名，关闭时恢复原名。
  Future<void> setShowRemarkAsName(bool value) async {
    final current = followUser.value;
    if (current == null) return;
    current.showRemarkAsName = value;
    await FollowService.instance.addFollow(current);
    followUser.refresh();
  }

  Future<void> pasteFromClipboard() async {
    final content = await Utils.getClipboard();
    if (content != null) {
      migrationUrlController.text = content;
    }
  }

  Future<void> parseAndMigrate() async {
    final url = migrationUrlController.text.trim();
    if (url.isEmpty) {
      AppOverlay.showToast('链接不能为空');
      return;
    }
    final result = await UrlParse.instance.parse(url);
    if (result.isEmpty || result.first == '') {
      AppOverlay.showToast('无法解析此链接');
      return;
    }
    final String newRoomId = result.first as String;
    final Site newSite = result[1] as Site;

    final current = followUser.value;
    if (current == null) return;

    // 防呆
    bool contain = FollowService.instance.getFollowExist("${newSite.id}_$newRoomId");
    if (contain == true) {
      AppOverlay.showToast('目标主播已关注，无需迁移');
      return;
    }

    final ctx = AppRouter.context;
    final confirmed = await showFloatingDialog<bool>(
      context: ctx,
      child: Builder(
        builder: (dialogContext) => AlertDialog(
          title: '确认迁移',
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('确定'),
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('从：${Sites.allSites[current.siteId]?.name}  房间号：${current.roomId}'),
              const SizedBox(height: 8),
              Text('到：${newSite.name}  房间号：$newRoomId'),
            ],
          ),
        ),
      ),
    );

    if (confirmed != true) return;

    await _migrateTo(newSite, newRoomId);
    AppOverlay.showToast('迁移成功');
  }

  @override
  Future<void> refreshData() async {
    final current = followUser.value;
    final site = Sites.allSites[current?.siteId];
    if (current == null || site == null) return;
    pageLoadding.value = true;
    try {
      await _migrateTo(site, current.roomId);
      AppOverlay.showToast('已刷新用户信息');
    } finally {
      pageLoadding.value = false;
    }
  }

  Future<void> _migrateTo(Site targetSite, String targetRoomId) async {
    final current = followUser.value;
    if (current == null) return;
    // 获取目标直播间详细信息 用于更新主播名和头像
    LiveRoomDetail detail = await targetSite.liveSite.getRoomDetail(roomId: targetRoomId);
    // 复制并更新关键信息
    final FollowUser newFollow = FollowUser(
        id: '${targetSite.id}_$targetRoomId',
        roomId: targetRoomId,
        siteId: targetSite.id,
        userName: detail.userName,
        face: detail.userAvatar,
        addTime: current.addTime,
        watchDuration: current.watchDuration,
        watchDurationSec: current.watchDurationSec,
        syncDuration: current.syncDuration,
        lastWatchTime: current.lastWatchTime,
        remark: current.remark,
        showRemarkAsName: current.showRemarkAsName,
        romanName: current.romanName)
      ..liveStatus.value = current.liveStatus.value;

    // 替换关注
    // 归属随迁移带走：多归属真源在 `FollowUserTag.userId`，而 `removeFollowUser`
    // 会把旧 id 从所有成员表里清掉 —— 所以旧归属必须在删之前记下来，
    // 换绑后再把新关注加回去，否则主播会掉进「未分组」。
    final tagNames = FollowService.instance.userTagNamesOf(current.id);
    await FollowService.instance.removeFollowUser(current.id);
    await FollowService.instance.addFollow(newFollow);
    for (final name in tagNames) {
      await FollowService.instance.addUserToTag(newFollow, name);
    }

    // 更新关注同时 更新历史记录数据
    History? oldHistory = HistoryService.instance.getHistory(current.id);
    // null直接生成
    if (oldHistory != null) {
      await HistoryService.instance.delHistory(oldHistory.id);
    }
    final History newHistory = History(
      id: '${targetSite.id}_$targetRoomId',
      roomId: targetRoomId,
      siteId: targetSite.id,
      userName: detail.userName,
      face: detail.userAvatar,
      watchDuration: newFollow.watchDuration,
      syncDuration: oldHistory?.syncDuration ?? 0,
      dailyWatchSeconds: Map<String, int>.from(oldHistory?.dailyWatchSeconds ?? const {}),
      dailySyncSeconds: Map<String, int>.from(oldHistory?.dailySyncSeconds ?? const {}),
      dailyWatchSessions: cloneWatchSessionMap(oldHistory?.dailyWatchSessions ?? const {}),
      updateTime: oldHistory?.updateTime ?? DateTime.now(),
    );
    await HistoryService.instance.addOrUpdateHistory(newHistory);

    // 刷新本地数据并更新UI
    await FollowService.instance.loadData(updateStatus: false);
    followUser.value = newFollow;
    _initMigrationSites();
    loadWatchHistory();
  }
}
