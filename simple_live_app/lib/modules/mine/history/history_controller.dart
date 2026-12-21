import 'package:get/get.dart';
import 'package:simple_live_app/app/controller/base_controller.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/app/ui_essentials.dart';
import 'package:simple_live_app/models/db/history.dart';
import 'package:simple_live_app/modules/mine/history/history_date_group.dart';
import 'package:simple_live_app/services/history_service.dart';

class HistoryController extends BasePageController<History> {
  HistoryController({
    DateTime Function()? nowProvider,
  }) : _nowProvider = nowProvider ?? DateTime.now;

  final DateTime Function() _nowProvider;

  /// 当前顶部日期快捷跳转栏高亮的分组 key。
  final RxString activeGroupKey = ''.obs;

  /// 按日期/月份归类后的只读分组视图；在 `Obx` 中访问会自动追踪 [list] 变化。
  List<HistoryDateGroup> get groupedHistories => groupHistoriesByDate(
        list,
        now: _nowProvider(),
      );

  @override
  Future<List<History>> getData(int page, int pageSize) {
    if (page > 1) {
      return Future.value([]);
    }
    serverHasMore = false;
    return Future.value(HistoryService.instance.getHistories());
  }

  Future<void> clean() async {
    if (list.isEmpty) {
      return;
    }
    final result = await Utils.showAlertDialog("确定要清空观看记录吗?", title: "清空观看记录");
    if (!result) {
      return;
    }
    list.clear();
    activeGroupKey.value = '';
    pageEmpty.value = true;
    await HistoryService.instance.historyClear();
  }

  Future<void> removeItem(History item) async {
    list.removeWhere((e) => e.id == item.id);
    pageEmpty.value = list.isEmpty;
    if (list.isEmpty) {
      activeGroupKey.value = '';
    }
    await HistoryService.instance.delHistory(item.id);
  }

  Future<void> removeGroup(HistoryDateGroup group) async {
    if (group.items.isEmpty) {
      return;
    }
    final confirmed = await Utils.showAlertDialog(
      "确定要删除「${group.title}」的 ${group.count.humanizedCount(locale: 'zh_CN')} 条观看记录吗？",
      title: "删除该时段记录",
    );
    if (!confirmed) {
      return;
    }
    final ids = group.items.map((e) => e.id).toSet();
    list.removeWhere((e) => ids.contains(e.id));
    pageEmpty.value = list.isEmpty;
    if (list.isEmpty) {
      activeGroupKey.value = '';
    }
    await HistoryService.instance.delHistories(ids);
  }
}
