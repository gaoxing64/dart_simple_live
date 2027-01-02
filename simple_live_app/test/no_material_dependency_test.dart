import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lib/ contains zero Material, Cupertino, or deprecated UI imports', () {
    final libDir = Directory('lib');
    expect(libDir.existsSync(), isTrue);

    final forbiddenPatterns = <RegExp>[
      RegExp(r"""import\s+['"]package:material_ui/"""),
      RegExp(r"""import\s+['"]package:flutter/material\.dart['"]"""),
      RegExp(r"""import\s+['"]package:cupertino_ui/"""),
      RegExp(r"""import\s+['"]package:flutter/cupertino\.dart['"]"""),
      RegExp(r"""import\s+['"]package:material_new_shapes/"""),
      RegExp(r"""import\s+['"]package:flutter_smart_dialog/"""),
      RegExp(r"""import\s+['"]package:easy_refresh/"""),
      RegExp(r"""import\s+['"]package:flutter_slidable/"""),
    ];

    final violations = <String>[];
    for (final entity in libDir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) {
        continue;
      }
      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        for (final pattern in forbiddenPatterns) {
          if (pattern.hasMatch(line)) {
            violations.add('${entity.path}:${i + 1}: ${line.trim()}');
          }
        }
      }
    }

    expect(
      violations,
      isEmpty,
      reason: 'Found forbidden UI imports:\n${violations.join('\n')}',
    );
  });

  test('pubspec.yaml excludes removed Material and deprecated UI packages', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final pkg in [
      'material_ui:',
      'cupertino_ui:',
      'material_new_shapes:',
      'flutter_smart_dialog:',
      'easy_refresh:',
      'flutter_slidable:',
      'uses-material-design: true',
    ]) {
      expect(pubspec.contains(pkg), isFalse, reason: 'pubspec.yaml still contains $pkg');
    }
  });
}
