// `Utils.scaleValue` 的纯函数单测：单画面弹幕按「视频区实际高度」缩放、
// 多开按格子高度缩放，两处都走这一条公式，边界必须钉住。
//
// 判定口径（designH = 720）：
//   - 放大侧 ratio > 1 → `pow(ratio, upSens)`；
//   - 缩小侧 ratio ≤ 1 → 线性 `1 - (1 - ratio) * downSens`；
//   - 灵敏度先夹到 upSens ≤ 1.5 / downSens ≤ 1.0；
//   - 结果夹到 [minSize, maxSize] 并四舍五入；
//   - 尺寸非法（0 / 负数 / 非有限）时原样返回基准值，不给布局期算出异常字号。
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/utils.dart';

void main() {
  group('放大侧（窗口高于设计分辨率）', () {
    test('1440 高 → pow(2, 0.9) 放大约 1.866 倍', () {
      expect(
        Utils.scaleValue(
          value: 16,
          playerH: 1440,
          designH: 720,
          upSens: 0.9,
          downSens: 0.5,
          minSize: 8,
          maxSize: 48,
        ),
        30.0,
      );
    });

    test('upSens 超过 1.5 时按 1.5 封顶', () {
      // ratio = 4，4^1.5 = 8 → 16 * 8 = 128，再被 maxSize 夹到 48
      expect(
        Utils.scaleValue(
          value: 16,
          playerH: 2880,
          designH: 720,
          upSens: 2.0,
          downSens: 0.5,
          minSize: 8,
          maxSize: 48,
        ),
        48.0,
      );
    });
  });

  group('缩小侧（窗口低于设计分辨率）', () {
    test('360 高、downSens 0.5 → 线性缩到 0.75 倍', () {
      expect(
        Utils.scaleValue(
          value: 16,
          playerH: 360,
          designH: 720,
          upSens: 0.9,
          downSens: 0.5,
          minSize: 8,
          maxSize: 48,
        ),
        12.0,
      );
    });

    test('downSens 超过 1.0 时按 1.0 封顶', () {
      // ratio = 0.5，downSens 1.5 → 1.0：adjusted = 0.5 → 16 * 0.5 = 8（恰好压线 minSize）
      expect(
        Utils.scaleValue(
          value: 16,
          playerH: 360,
          designH: 720,
          upSens: 0.9,
          downSens: 1.5,
          minSize: 8,
          maxSize: 48,
        ),
        8.0,
      );
    });

    test('结果低于 minSize 时夹到 minSize', () {
      expect(
        Utils.scaleValue(
          value: 8,
          playerH: 72,
          designH: 720,
          upSens: 0.9,
          downSens: 1.0,
          minSize: 8,
          maxSize: 48,
        ),
        8.0,
      );
    });
  });

  group('取整', () {
    test('非整数结果四舍五入', () {
      // ratio = 800/720，sqrt 后约 1.0541 → 16 * 1.0541 ≈ 16.865 → 17
      expect(
        Utils.scaleValue(
          value: 16,
          playerH: 800,
          designH: 720,
          upSens: 0.5,
          downSens: 0.5,
          minSize: 8,
          maxSize: 48,
        ),
        17.0,
      );
    });
  });

  group('非法尺寸兜底', () {
    test('布局期高度为 0 / 负数 / 非有限时原样返回基准值', () {
      for (final badHeight in [0.0, -1.0, double.nan, double.infinity]) {
        expect(
          Utils.scaleValue(
            value: 16,
            playerH: badHeight,
            designH: 720,
            upSens: 0.9,
            downSens: 0.5,
            minSize: 8,
            maxSize: 48,
          ),
          16.0,
          reason: 'playerH=$badHeight 不应缩放',
        );
      }
    });

    test('设计高度非法或 min >= max 时原样返回基准值', () {
      expect(
        Utils.scaleValue(
          value: 16,
          playerH: 1440,
          designH: 0,
          upSens: 0.9,
          downSens: 0.5,
          minSize: 8,
          maxSize: 48,
        ),
        16.0,
      );
      expect(
        Utils.scaleValue(
          value: 16,
          playerH: 1440,
          designH: 720,
          upSens: 0.9,
          downSens: 0.5,
          minSize: 48,
          maxSize: 48,
        ),
        16.0,
      );
    });
  });
}
