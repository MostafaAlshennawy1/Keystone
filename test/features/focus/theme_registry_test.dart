import 'package:flutter/material.dart';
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
      final p1 = registry.painterFor(spec.id);
      final p2 = registry.painterFor(spec.id);
      expect(p1, isNotNull);
      expect(p1.shouldRepaint(p2), isFalse);
    }
    expect(registry.byId('unknown-theme').id, 'pomodoro');
  });

  test('Signature themes define faithful visual tokens', () {
    expect(ThemeRegistry.pomodoro.showPixelTomato, isTrue);
    expect(ThemeRegistry.pomodoro.backgroundColor, const Color(0xFF0D0D0E));
    expect(ThemeRegistry.pomodoro.digitColor, const Color(0xFFF2EFE9));
    expect(ThemeRegistry.pomodoro.accentColor, const Color(0xFFE05A2B));

    expect(ThemeRegistry.cyberpunk.backgroundColor, const Color(0xFF07090B));
    expect(ThemeRegistry.cyberpunk.digitColor, const Color(0xFFE8FF3A));
    expect(ThemeRegistry.cyberpunk.digitShadows, hasLength(2));

    expect(ThemeRegistry.vice.backgroundColor, const Color(0xFF1A0B2E));
    expect(ThemeRegistry.vice.backgroundGradientEnd, const Color(0xFF3B0F3F));
    expect(ThemeRegistry.vice.digitColor, const Color(0xFFF7D9E3));
    expect(ThemeRegistry.vice.digitShadows, isNotEmpty);

    expect(ThemeRegistry.norse.backgroundColor, const Color(0xFF161719));
    expect(ThemeRegistry.norse.digitColor, const Color(0xFFE9E2D6));
    expect(ThemeRegistry.norse.digitShadows, isNotEmpty);

    expect(ThemeRegistry.eighties.backgroundColor, const Color(0xFF07171A));
    expect(ThemeRegistry.eighties.digitColor, const Color(0xFFF4EFE6));
    expect(ThemeRegistry.eighties.digitShadows, hasLength(2));
  });
}
