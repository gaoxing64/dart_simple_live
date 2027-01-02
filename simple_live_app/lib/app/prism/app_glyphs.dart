import 'dart:math' as math;

import 'package:prism_ui/icons/glyph.dart';

/// 应用专属的 24×24 描边引擎图标（配合 `GlyphIcon` / `AnimatedGlyph` 支持空心↔实心平滑填充）。
abstract final class AppGlyphs {
  /// 首页：圆角小屋，选中时门洞反白镂空。
  static const home = Glyph([
    GlyphPath(
      'M4.5 10.6L11.2 4.9C11.66 4.51 12.34 4.51 12.8 4.9L19.5 10.6'
      'C19.82 10.87 20 11.27 20 11.69V18.2C20 19.3 19.1 20.2 18 20.2H6'
      'C4.9 20.2 4 19.3 4 18.2V11.69C4 11.27 4.18 10.87 4.5 10.6Z',
    ),
    GlyphPolyline([
      GlyphVertex(9.8, 19.8),
      GlyphVertex(9.8, 14.3, 1.4),
      GlyphVertex(14.2, 14.3, 1.4),
      GlyphVertex(14.2, 19.8),
    ], role: GlyphRole.detail),
  ]);

  /// 关注：对称圆润心形。
  static const follow = Glyph([
    GlyphPath(
      'M12 19.9C12 19.9 4.2 14.9 4.2 9.4'
      'C4.2 6.8 6.2 4.9 8.6 4.9'
      'C10.1 4.9 11.3 5.6 12 6.8'
      'C12.7 5.6 13.9 4.9 15.4 4.9'
      'C17.8 4.9 19.8 6.8 19.8 9.4'
      'C19.8 14.9 12 19.9 12 19.9Z',
    ),
  ]);

  /// 分类：四枚超椭圆方格。
  static const category = Glyph([
    GlyphBox(4.2, 4.2, 10.8, 10.8, 2.6),
    GlyphBox(13.2, 4.2, 19.8, 10.8, 2.6),
    GlyphBox(4.2, 13.2, 10.8, 19.8, 2.6),
    GlyphBox(13.2, 13.2, 19.8, 19.8, 2.6),
  ]);

  /// 我的：人物头像 + 圆润肩部轮廓。
  static const mine = Glyph([
    GlyphCircle(12, 8.2, 3.6),
    GlyphPath(
      'M5.1 19.2C5.1 15.9 8.1 13.9 12 13.9'
      'C15.9 13.9 18.9 15.9 18.9 19.2'
      'C18.9 19.8 18.4 20.2 17.8 20.2H6.2'
      'C5.6 20.2 5.1 19.8 5.1 19.2Z',
    ),
  ]);

  /// 刷新：缺口圆环 + 箭头。
  static const refresh = Glyph([
    GlyphArc(12, 12, 7.6, -math.pi * 0.18, math.pi * 1.62, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(16.2, 5.2),
      GlyphVertex(19.6, 8.1),
      GlyphVertex(16.4, 10.2),
    ], role: GlyphRole.line),
  ]);

  /// 关闭 / 返回外围常用占位。
  static const info = Glyph([
    GlyphCircle(12, 12, 8.8),
    GlyphCircle(12, 8.2, 0.9, role: GlyphRole.detail, solid: true),
    GlyphPolyline([
      GlyphVertex(12, 11.4),
      GlyphVertex(12, 16.0),
    ], role: GlyphRole.detail),
  ]);

  /// 成功勾选圆。
  static const checkCircle = Glyph([
    GlyphCircle(12, 12, 8.8),
    GlyphPolyline([
      GlyphVertex(8.2, 12.2),
      GlyphVertex(10.8, 14.8),
      GlyphVertex(15.8, 9.5),
    ], role: GlyphRole.detail),
  ]);
}
