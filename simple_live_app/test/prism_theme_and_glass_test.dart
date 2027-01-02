import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:simple_live_app/app/prism/app_theme.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/services/settings_export_policy.dart';

import 'support/prism_test_app.dart';

void main() {
  group('LiquidGlassLevel', () {
    test('defaults to standard on all platforms', () {
      expect(LiquidGlassLevel.defaultLevel, LiquidGlassLevel.standard);
      expect(LiquidGlassLevel.defaultLevel.quality, LiquidGlassQuality.standard);
    });

    test('maps storage values cleanly to off / standard / ultra', () {
      expect(LiquidGlassLevel.fromStorage(0), LiquidGlassLevel.off);
      expect(LiquidGlassLevel.fromStorage(0).quality, isNull);
      expect(LiquidGlassLevel.fromStorage(1), LiquidGlassLevel.standard);
      expect(LiquidGlassLevel.fromStorage(1).quality, LiquidGlassQuality.standard);
      expect(LiquidGlassLevel.fromStorage(2), LiquidGlassLevel.ultra);
      expect(LiquidGlassLevel.fromStorage(2).quality, LiquidGlassQuality.ultra);
      expect(LiquidGlassLevel.fromStorage(null), LiquidGlassLevel.standard);
      expect(LiquidGlassLevel.fromStorage(99), LiquidGlassLevel.standard);
    });
  });

  group('ColorStyleExt', () {
    test('round-trips all ColorStyle values and falls back to soft', () {
      for (final style in ColorStyle.values) {
        expect(ColorStyleExt.fromStorage(style.index), style);
        expect(style.label, isNotEmpty);
      }
      expect(ColorStyleExt.fromStorage(null), ColorStyle.soft);
      expect(ColorStyleExt.fromStorage(-1), ColorStyle.soft);
      expect(ColorStyleExt.fromStorage(999), ColorStyle.soft);
    });
  });

  group('SettingsExportPolicy', () {
    test('syncs kColorStyle but keeps kLiquidGlassQuality local only', () {
      expect(
        SettingsExportPolicy.allowlist.contains(LocalStorageService.kColorStyle),
        isTrue,
      );
      expect(
        SettingsExportPolicy.allowlist.contains(LocalStorageService.kLiquidGlassQuality),
        isFalse,
      );
    });
  });

  group('PrismApp glass quality switching', () {
    testWidgets('renders cleanly across off, standard, and ultra modes', (tester) async {
      for (final level in LiquidGlassLevel.values) {
        await tester.pumpWidget(
          wrapPrismTestApp(
            const Center(child: Text('prism-ok')),
            liquidGlass: level.quality,
          ),
        );
        await tester.pump();
        expect(find.text('prism-ok'), findsOneWidget);
      }
    });
  });
}
