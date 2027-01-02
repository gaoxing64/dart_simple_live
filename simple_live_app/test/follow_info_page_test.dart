import 'package:flutter_test/flutter_test.dart';
import 'support/prism_test_app.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/models/db/follow_user.dart';
import 'package:simple_live_app/modules/follow_user/follow_info_setting/follow_info_controller.dart';
import 'package:simple_live_app/modules/follow_user/follow_info_setting/follow_info_page.dart';
import 'package:simple_live_app/modules/follow_user/follow_info_setting/watch_heatmap.dart';

class _FakeFollowInfoController extends FollowInfoController {
  _FakeFollowInfoController() {
    followUser.value = FollowUser(
      id: 'huya_123',
      roomId: '123',
      siteId: 'huya',
      userName: '测试主播',
      face: '',
      addTime: DateTime(2026, 1, 1),
    );
    isFollowed.value = false;
  }

  @override
  // ignore: must_call_super
  void onInit() {}
}

void main() {
  testWidgets('未关注主播详情不展示观看时长热力图', (tester) async {
    Get.testMode = true;
    Get.reset();
    Get.put<FollowInfoController>(_FakeFollowInfoController());
    addTearDown(() => Get.reset());

    await tester.pumpWidget(
      wrapPrismTestApp(const FollowInfoPage()),
    );
    await tester.pump();

    expect(
      find.text('关注该主播后，才能设置分组、备注，并在主播迁移平台时保留观看记录。'),
      findsOneWidget,
    );
    expect(find.text('观看历史'), findsNothing);
    expect(find.byType(WatchHeatmap), findsNothing);
  });
}
