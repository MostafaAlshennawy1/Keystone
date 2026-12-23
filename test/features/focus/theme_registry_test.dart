import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/features/focus/presentation/themes/theme_registry.dart';

void main() {
  test('ThemeRegistry registers all 17 Keystone themes with painters', () {
    final registry = ThemeRegistry();
    expect(registry.all, hasLength(17));
    expect(registry.all.map((t) => t.id).toList(), [
      'pomodoro',
      'cyberpunk',
      'vice',
      'norse',
      'eighties',
      'citadel',
      'hollow',
      'lab',
      'dune',
      'terminal',
      'arcade',
      'handheld',
      'cassette',
      'rain',
      'zen',
      'mist',
      'candle',
    ]);
    for (final spec in registry.all) {
      expect(registry.byId(spec.id), spec);
      expect(registry.painterFor(spec.id), isNotNull);
    }
    expect(registry.byId('unknown-theme').id, 'pomodoro');
  });
}
