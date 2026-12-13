import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/modules/live_room/player/recovery_coalescer.dart';

void main() {
  late DateTime clock;
  RecoveryCoalescer build() => RecoveryCoalescer(
        cooldown: const Duration(milliseconds: 1500),
        now: () => clock,
      );

  setUp(() {
    clock = DateTime(2026, 12, 8, 21, 0, 0);
  });

  test('单飞：同一瞬间的多条失败事件只有第一条获得恢复权', () {
    final gate = build();
    final acquired = List.generate(20, (_) => gate.tryAcquire());
    expect(acquired.where((ok) => ok), hasLength(1));
  });

  test('释放后冷却期内仍不放行，冷却期满后放行', () {
    final gate = build();
    expect(gate.tryAcquire(), isTrue);
    gate.release();
    expect(gate.tryAcquire(), isFalse, reason: '冷却期内拒绝');

    clock = clock.add(const Duration(milliseconds: 1600));
    expect(gate.tryAcquire(), isTrue, reason: '冷却期满放行');
  });

  test('执行中即使冷却期满也不重入', () {
    final gate = build();
    expect(gate.tryAcquire(), isTrue);
    clock = clock.add(const Duration(seconds: 10));
    expect(gate.tryAcquire(), isFalse, reason: '执行中禁止并行恢复');
    gate.release();
    expect(gate.tryAcquire(), isTrue, reason: '释放后即可再次申请');
  });

  test('reset 立即解除抑制（手动换房/换清晰度）', () {
    final gate = build();
    expect(gate.tryAcquire(), isTrue);
    gate.reset();
    expect(gate.tryAcquire(), isTrue, reason: 'reset 后无冷却、无单飞');
  });
}
