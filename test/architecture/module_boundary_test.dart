import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'no Dart file outside lib/modules/codeforces/ imports modules/codeforces/',
    () {
      final libDir = Directory('lib');
      expect(libDir.existsSync(), isTrue, reason: 'Expected lib/ directory.');

      final forbiddenImport = RegExp(
        r'''^\s*import\s+['"][^'"]*modules/codeforces/''',
      );
      final violations = <String>[];

      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;

        final normalizedPath = entity.path.replaceAll('\\', '/');
        if (normalizedPath.startsWith('lib/modules/codeforces/')) continue;
        // Single composition root allowed to register the /modules/codeforces route.
        if (normalizedPath == 'lib/core/routing/app_router.dart') continue;

        final lines = entity.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (forbiddenImport.hasMatch(lines[i])) {
            violations.add('$normalizedPath:${i + 1}: ${lines[i].trim()}');
          }
        }
      }

      expect(
        violations,
        isEmpty,
        reason:
            'Core/feature code must not import optional module '
            'modules/codeforces/:\n${violations.join('\n')}',
      );
    },
  );
}
