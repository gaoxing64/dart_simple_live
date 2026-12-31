import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';

class _FakeRoom extends LiveRoomController {
  _FakeRoom() : super(pSite: Sites.allSites.values.first, pRoomId: 'form-test');

  @override
  Future<void> applyTargetVolume() async {}

  @override
  void updateScaleMode() {}

  @override
  void onClose() {}
}

class _FakeSettings extends AppSettingsController {
  @override
  // ignore: must_call_super
  Future<void> onInit() async {}

  @override
  void setAspectWidth(int e) => aspectWidth.value = e;

  @override
  void setAspectHeight(int e) => aspectHeight.value = e;

  @override
  void setAspectByUser(double e) => aspectByUser.value = e;

  @override
  void setScaleMode(int e) => scaleMode.value = e;
}

void main() {
  setUp(() {
    Get.testMode = true;
    Get.put<AppSettingsController>(_FakeSettings());
  });

  tearDown(Get.reset);

  testWidgets('画面比例表单支持键盘下一步和提交', (tester) async {
    final room = _FakeRoom();
    addTearDown(room.onClose);

    await tester.pumpWidget(
      GetMaterialApp(
        navigatorObservers: [FlutterSmartDialog.observer],
        builder: FlutterSmartDialog.init(),
        home: const Scaffold(body: SizedBox()),
      ),
    );

    room.showAspectRatioSheet();
    await tester.pumpAndSettle();

    expect(
      find.byType(BottomSheet),
      findsNothing,
      reason: '横屏 800×600 下应走右侧面板',
    );
    final fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(fields, hasLength(2));
    expect(fields[0].textInputAction, TextInputAction.next);
    expect(fields[1].textInputAction, TextInputAction.done);
    expect(fields[1].onSubmitted, isNotNull);

    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('自定义缩放比例'), findsNothing);
  });

  testWidgets('竖屏画面比例表单走底部抽屉且提交后关闭', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final room = _FakeRoom();
    addTearDown(room.onClose);

    await tester.pumpWidget(
      GetMaterialApp(
        navigatorObservers: [FlutterSmartDialog.observer],
        builder: FlutterSmartDialog.init(),
        home: const Scaffold(body: SizedBox()),
      ),
    );

    room.showAspectRatioSheet();
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsOneWidget);
    final fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(fields, hasLength(2));
    expect(fields[0].textInputAction, TextInputAction.next);
    expect(fields[1].textInputAction, TextInputAction.done);

    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });
}
