import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/features/focus/presentation/themes/theme_registry.dart';

void main() {
  test('ThemeRegistry registers all 5 Keystone themes with painters', () {
    final registry = ThemeRegistry();
    expect(registry.all.map((t) => t.id).toList(), [
      'pomodoro',
      'cyberpunk',
      'vice',
      'norse',
      'eighties',
    ]);
    for (final spec in registry.all) {
      expect(registry.byId(spec.id), spec);
      expect(registry.painterFor(spec.id), isNotNull);
    }
    expect(registry.byId('unknown-theme').id, 'pomodoro');
  });
}
