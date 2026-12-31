import 'package:flutter_test/flutter_test.dart';
import 'package:livecore/livecore.dart';
import 'package:simple_live_app/modules/live_room/player/cdn_auto_optimizer.dart';
import 'package:simple_live_app/modules/live_room/player/cdn_optimization_policy.dart';
import 'package:simple_live_app/modules/live_room/player/playback_starvation_detector.dart';

void main() {
  PlaybackHealthSample sample({
    bool paused = false,
    bool pausedForCache = false,
    double inputMbps = 10,
    double videoMbps = 10,
    double cacheSeconds = 2,
    double buffering = 100,
  }) {
    return PlaybackHealthSample(
      paused: paused,
      pausedForCache: pausedForCache,
      inputBitsPerSecond: inputMbps * 1000000,
      videoBitsPerSecond: videoMbps * 1000000,
      cacheSeconds: cacheSeconds,
      cacheBufferingState: buffering,
    );
  }

  group('CdnStallTracker', () {
    test('连续缓冲 9 秒后恢复不触发；满 10 秒才触发', () {
      var now = DateTime(2026, 12, 22, 1, 0, 0);
      final tracker = CdnStallTracker(clock: () => now);

      expect(tracker.add(sample(pausedForCache: true)), isFalse);
      now = now.add(const Duration(seconds: 9));
      expect(tracker.add(sample(pausedForCache: true)), isFalse);

      // 恢复后清零
      now = now.add(const Duration(seconds: 1));
      expect(tracker.add(sample(pausedForCache: false)), isFalse);
      expect(tracker.isBuffering, isFalse);

      // 重新开始缓冲，满 10 秒才触发
      now = now.add(const Duration(seconds: 2));
      expect(tracker.add(sample(pausedForCache: true)), isFalse);
      now = now.add(const Duration(seconds: 9));
      expect(tracker.add(sample(pausedForCache: true)), isFalse);
      now = now.add(const Duration(seconds: 1));
      expect(tracker.add(sample(pausedForCache: true)), isTrue);
    });

    test('多次短卡顿不累加', () {
      var now = DateTime(2026, 12, 22, 1, 0, 0);
      final tracker = CdnStallTracker(clock: () => now);

      for (var i = 0; i < 5; i++) {
        expect(tracker.add(sample(pausedForCache: true)), isFalse);
        now = now.add(const Duration(seconds: 6));
        expect(tracker.add(sample(pausedForCache: true)), isFalse);
        now = now.add(const Duration(seconds: 1));
        expect(tracker.add(sample(pausedForCache: false)), isFalse);
        now = now.add(const Duration(seconds: 1));
      }
    });

    test('主动暂停、拖动时移和单纯低缓存/低速率均不触发', () {
      var now = DateTime(2026, 12, 22, 1, 0, 0);
      final tracker = CdnStallTracker(clock: () => now);

      // 低缓存低输入速率连续 20 秒也不触发
      for (var i = 0; i <= 20; i++) {
        expect(
          tracker.add(sample(inputMbps: 0.5, videoMbps: 10, cacheSeconds: 0.1, buffering: 10)),
          isFalse,
        );
        now = now.add(const Duration(seconds: 1));
      }

      // 主动暂停清零
      expect(tracker.add(sample(pausedForCache: true)), isFalse);
      now = now.add(const Duration(seconds: 9));
      expect(tracker.add(sample(paused: true, pausedForCache: true)), isFalse);
      now = now.add(const Duration(seconds: 5));
      expect(tracker.add(sample(pausedForCache: true)), isFalse);

      // 时移交互清零
      now = now.add(const Duration(seconds: 5));
      expect(tracker.add(sample(pausedForCache: true), interacting: true), isFalse);
      now = now.add(const Duration(seconds: 5));
      expect(tracker.add(sample(pausedForCache: true)), isFalse);
    });
  });

  group('CdnAutoAttemptLimiter', () {
    test('每轮结束后冷却 60 秒；10 分钟最多计入 3 轮；窗口移出后恢复', () {
      var now = DateTime(2026, 12, 22, 1, 0, 0);
      final limiter = CdnAutoAttemptLimiter(clock: () => now);

      expect(limiter.canAttempt(), isTrue);

      // 第 1 轮：找不到候选也计入
      limiter.recordFinished(CdnAutoSwitchOutcome.noCandidate);
      now = now.add(const Duration(seconds: 59));
      expect(limiter.canAttempt(), isFalse);
      now = now.add(const Duration(seconds: 1));
      expect(limiter.canAttempt(), isTrue);

      // 第 2 轮：请求失败也计入
      limiter.recordFinished(CdnAutoSwitchOutcome.requestFailed);
      now = now.add(const Duration(seconds: 60));
      expect(limiter.canAttempt(), isTrue);

      // 第 3 轮：切换成功计入
      limiter.recordFinished(CdnAutoSwitchOutcome.switched);
      now = now.add(const Duration(seconds: 60));
      expect(limiter.canAttempt(), isFalse);
      expect(limiter.attemptsInWindow(), 3);

      // 第 1 轮移出 10 分钟窗口（1:00:00 -> 1:10:00）
      now = DateTime(2026, 12, 22, 1, 10, 0);
      expect(limiter.attemptsInWindow(), 2);
      expect(limiter.canAttempt(), isTrue);
    });

    test('取消的轮次不计入频次也不触发冷却', () {
      final now = DateTime(2026, 12, 22, 1, 0, 0);
      final limiter = CdnAutoAttemptLimiter(clock: () => now);

      limiter.recordFinished(CdnAutoSwitchOutcome.cancelledByRecovery);
      limiter.recordFinished(CdnAutoSwitchOutcome.cancelledByUser);
      limiter.recordFinished(CdnAutoSwitchOutcome.cancelledByExit);

      expect(limiter.attemptsInWindow(), 0);
      expect(limiter.canAttempt(), isTrue);
    });

    test('只有自动切换成功才弹出提示', () {
      expect(kCdnAutoSwitchSuccessToast, '已自动切换至更优 CDN');
      for (final outcome in CdnAutoSwitchOutcome.values) {
        expect(outcome.shouldShowToast, outcome == CdnAutoSwitchOutcome.switched, reason: outcome.name);
      }
    });
  });

  group('候选选择与开关矩阵', () {
    test('排除当前卡顿家族与已拉黑节点，优先匹配平台池', () {
      String fam(String h) => h.replaceFirst(RegExp(r'^pull-(?:flv|hls)-'), 'pull-');
      final picked = selectStallFallbackCandidate(
        hosts: const [
          'pull-flv-a.douyincdn.com',
          'pull-hls-a.douyincdn.com',
          'pull-flv-unknown.douyincdn.com',
          'pull-flv-b.douyincdn.com',
        ],
        blockedFamily: 'pull-a.douyincdn.com',
        familyOf: fam,
        isBlocked: (_) => false,
        poolFamilies: const {'pull-b.douyincdn.com'},
      );
      expect(picked, 3);

      final none = selectStallFallbackCandidate(
        hosts: const ['pull-flv-a.douyincdn.com', 'pull-hls-a.douyincdn.com'],
        blockedFamily: 'pull-a.douyincdn.com',
        familyOf: fam,
        isBlocked: (_) => false,
      );
      expect(none, -1);
    });

    test('两项开关四种组合', () {
      const offOff = CdnOptimizationFlags(startupOptimize: false, stallAutoOptimize: false);
      expect(offOff.shouldRankOnStartup, isFalse);
      expect(offOff.shouldProbeAfterFirstFrame, isFalse);
      expect(offOff.shouldRecordScores, isFalse);
      expect(offOff.shouldSupplementAfterFirstFrame, isFalse);
      expect(offOff.shouldAutoSwitchOnStall, isFalse);
      expect(offOff.shouldPassiveLearn, isTrue);

      const onOff = CdnOptimizationFlags(startupOptimize: true, stallAutoOptimize: false);
      expect(onOff.shouldRankOnStartup, isTrue);
      expect(onOff.shouldProbeAfterFirstFrame, isTrue);
      expect(onOff.shouldRecordScores, isTrue);
      expect(onOff.shouldSupplementAfterFirstFrame, isTrue);
      expect(onOff.shouldAutoSwitchOnStall, isFalse);
      expect(onOff.shouldPassiveLearn, isTrue);

      const offOn = CdnOptimizationFlags(startupOptimize: false, stallAutoOptimize: true);
      expect(offOn.shouldRankOnStartup, isFalse);
      expect(offOn.shouldProbeAfterFirstFrame, isFalse);
      expect(offOn.shouldRecordScores, isFalse);
      expect(offOn.shouldSupplementAfterFirstFrame, isFalse);
      expect(offOn.shouldAutoSwitchOnStall, isTrue);
      expect(offOn.shouldPassiveLearn, isTrue);

      const onOn = CdnOptimizationFlags(startupOptimize: true, stallAutoOptimize: true);
      expect(onOn.shouldRankOnStartup, isTrue);
      expect(onOn.shouldProbeAfterFirstFrame, isTrue);
      expect(onOn.shouldRecordScores, isTrue);
      expect(onOn.shouldSupplementAfterFirstFrame, isTrue);
      expect(onOn.shouldAutoSwitchOnStall, isTrue);
      expect(onOn.shouldPassiveLearn, isTrue);
    });

    test('关闭起播优选时保持平台原始顺序并保留结构化信息', () {
      final urls = [
        'http://pull-hls-b.douyincdn.com:8080/live/stream.m3u8?sign=1',
        'http://pull-flv-a.douyincdn.com/live/stream.flv?sign=2',
      ];
      final lines = parsePlayLinesPreserveOrder(urls);
      expect(lines.map((e) => e.url).toList(), urls);
      expect(lines[0].host, 'pull-hls-b.douyincdn.com');
      expect(lines[0].kind, LiveLineKind.hls);
      expect(lines[0].originIndex, 0);
      expect(lines[1].host, 'pull-flv-a.douyincdn.com');
      expect(lines[1].kind, LiveLineKind.flv);
      expect(lines[1].originIndex, 1);
    });
  });
}
