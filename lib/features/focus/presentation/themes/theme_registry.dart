import 'dart:math' as math;

import 'package:flutter/rendering.dart';

import '../../domain/entities/focus_theme_spec.dart';

typedef _ThemePainterBuilder = CustomPainter Function(FocusThemeSpec theme);

/// Singleton registry of all 17 built-in Keystone focus screen themes and their
/// geometric backdrop painters (zero trademarks, zero raster assets).
class ThemeRegistry {
  ThemeRegistry._();

  static final ThemeRegistry instance = ThemeRegistry._();

  factory ThemeRegistry() => instance;

  // --- Original 5 themes ---
  static const FocusThemeSpec pomodoro = FocusThemeSpec(
    id: 'pomodoro',
    displayName: 'Pomodoro',
    backgroundColor: Color(0xFF0D0D0E),
    digitColor: Color(0xFFF2EFE9),
    accentColor: Color(0xFFE05A2B),
    mutedColor: Color(0xFF8C8984),
  );

  static const FocusThemeSpec cyberpunk = FocusThemeSpec(
    id: 'cyberpunk',
    displayName: 'Cyberpunk',
    backgroundColor: Color(0xFF07090B),
    digitColor: Color(0xFFE8FF3A),
    accentColor: Color(0xFFE8FF3A),
    mutedColor: Color(0xFF6B7770),
  );

  static const FocusThemeSpec vice = FocusThemeSpec(
    id: 'vice',
    displayName: 'Vice',
    backgroundColor: Color(0xFF1A0B2E),
    digitColor: Color(0xFFF7D9E3),
    accentColor: Color(0xFFFF5E7E),
    mutedColor: Color(0xFF9C7AA0),
  );

  static const FocusThemeSpec norse = FocusThemeSpec(
    id: 'norse',
    displayName: 'Norse',
    backgroundColor: Color(0xFF161719),
    digitColor: Color(0xFFE9E2D6),
    accentColor: Color(0xFFB4432A),
    mutedColor: Color(0xFF87837B),
    unlockId: 'theme.norse',
  );

  static const FocusThemeSpec eighties = FocusThemeSpec(
    id: 'eighties',
    displayName: 'Eighties',
    backgroundColor: Color(0xFF07171A),
    digitColor: Color(0xFFF4EFE6),
    accentColor: Color(0xFF2DD4BF),
    mutedColor: Color(0xFF67898E),
    unlockId: 'theme.eighties',
  );

  // --- Games (4) ---
  static const FocusThemeSpec citadel = FocusThemeSpec(
    id: 'citadel',
    displayName: 'Citadel',
    backgroundColor: Color(0xFF110E0D),
    digitColor: Color(0xFFF3E5CE),
    accentColor: Color(0xFFD97724),
    mutedColor: Color(0xFF8A7B6D),
  );

  static const FocusThemeSpec hollow = FocusThemeSpec(
    id: 'hollow',
    displayName: 'Hollow',
    backgroundColor: Color(0xFF091318),
    digitColor: Color(0xFFDDEAF0),
    accentColor: Color(0xFF76C7C0),
    mutedColor: Color(0xFF5D7B87),
  );

  static const FocusThemeSpec lab = FocusThemeSpec(
    id: 'lab',
    displayName: 'Aperture Lab',
    backgroundColor: Color(0xFF121519),
    digitColor: Color(0xFFEDF2F7),
    accentColor: Color(0xFF38BDF8),
    mutedColor: Color(0xFF7B8794),
  );

  static const FocusThemeSpec dune = FocusThemeSpec(
    id: 'dune',
    displayName: 'Golden Dune',
    backgroundColor: Color(0xFF21150F),
    digitColor: Color(0xFFFCECD2),
    accentColor: Color(0xFFE9A23B),
    mutedColor: Color(0xFFA6876C),
  );

  // --- Retro (4) ---
  static const FocusThemeSpec terminal = FocusThemeSpec(
    id: 'terminal',
    displayName: 'Amber CRT',
    backgroundColor: Color(0xFF0A0804),
    digitColor: Color(0xFFFFB000),
    accentColor: Color(0xFFFFB000),
    mutedColor: Color(0xFF8C6200),
  );

  static const FocusThemeSpec arcade = FocusThemeSpec(
    id: 'arcade',
    displayName: 'Star Arcade',
    backgroundColor: Color(0xFF0E0A24),
    digitColor: Color(0xFFFFF5D6),
    accentColor: Color(0xFFFF4FD8),
    mutedColor: Color(0xFF7E76A8),
  );

  static const FocusThemeSpec handheld = FocusThemeSpec(
    id: 'handheld',
    displayName: 'Pocket LCD',
    backgroundColor: Color(0xFF9BBC0F),
    digitColor: Color(0xFF0F380F),
    accentColor: Color(0xFF306230),
    mutedColor: Color(0xFF306230),
  );

  static const FocusThemeSpec cassette = FocusThemeSpec(
    id: 'cassette',
    displayName: 'Cassette Deck',
    backgroundColor: Color(0xFF1C1917),
    digitColor: Color(0xFFF5EFE6),
    accentColor: Color(0xFFF97316),
    mutedColor: Color(0xFF8D847B),
  );

  // --- Calm (4) ---
  static const FocusThemeSpec rain = FocusThemeSpec(
    id: 'rain',
    displayName: 'Midnight Rain',
    backgroundColor: Color(0xFF0D141A),
    digitColor: Color(0xFFE4ECF2),
    accentColor: Color(0xFF7CAAD1),
    mutedColor: Color(0xFF697D8E),
  );

  static const FocusThemeSpec zen = FocusThemeSpec(
    id: 'zen',
    displayName: 'Washi Ink',
    backgroundColor: Color(0xFFF2EDE4),
    digitColor: Color(0xFF1C1B19),
    accentColor: Color(0xFFC23B2B),
    mutedColor: Color(0xFF7A746B),
  );

  static const FocusThemeSpec mist = FocusThemeSpec(
    id: 'mist',
    displayName: 'Northern Mist',
    backgroundColor: Color(0xFF111816),
    digitColor: Color(0xFFEAE7DC),
    accentColor: Color(0xFF84A98C),
    mutedColor: Color(0xFF6C7D75),
  );

  static const FocusThemeSpec candle = FocusThemeSpec(
    id: 'candle',
    displayName: 'Candlelight',
    backgroundColor: Color(0xFF120E0B),
    digitColor: Color(0xFFF4E8D6),
    accentColor: Color(0xFFE29E4A),
    mutedColor: Color(0xFF877664),
  );

  static const List<FocusThemeSpec> _themes = [
    pomodoro,
    cyberpunk,
    vice,
    norse,
    eighties,
    citadel,
    hollow,
    lab,
    dune,
    terminal,
    arcade,
    handheld,
    cassette,
    rain,
    zen,
    mist,
    candle,
  ];

  static final Map<String, FocusThemeSpec> _byId = {
    for (final theme in _themes) theme.id: theme,
  };

  static final Map<String, _ThemePainterBuilder> _painters = {
    pomodoro.id: _PomodoroBackdropPainter.new,
    cyberpunk.id: _CyberpunkBackdropPainter.new,
    vice.id: _ViceBackdropPainter.new,
    norse.id: _NorseBackdropPainter.new,
    eighties.id: _EightiesBackdropPainter.new,
    citadel.id: _CitadelBackdropPainter.new,
    hollow.id: _HollowBackdropPainter.new,
    lab.id: _LabBackdropPainter.new,
    dune.id: _DuneBackdropPainter.new,
    terminal.id: _TerminalBackdropPainter.new,
    arcade.id: _ArcadeBackdropPainter.new,
    handheld.id: _HandheldBackdropPainter.new,
    cassette.id: _CassetteBackdropPainter.new,
    rain.id: _RainBackdropPainter.new,
    zen.id: _ZenBackdropPainter.new,
    mist.id: _MistBackdropPainter.new,
    candle.id: _CandleBackdropPainter.new,
  };

  List<FocusThemeSpec> get all => _themes;

  FocusThemeSpec byId(String themeId) => _byId[themeId] ?? pomodoro;

  CustomPainter painterFor(String themeId) {
    final spec = byId(themeId);
    final builder = _painters[spec.id] ?? _PomodoroBackdropPainter.new;
    return builder(spec);
  }
}

abstract class _ThemeBackdropPainter extends CustomPainter {
  const _ThemeBackdropPainter(this.theme);

  final FocusThemeSpec theme;

  @override
  bool shouldRepaint(covariant _ThemeBackdropPainter oldDelegate) {
    return oldDelegate.theme != theme;
  }
}

class _PomodoroBackdropPainter extends _ThemeBackdropPainter {
  const _PomodoroBackdropPainter(super.theme);

  static const List<String> _sprite = [
    '....GG....',
    '...GGGG...',
    '..RRRRRR..',
    '.RRRRRRRR.',
    '.RRRRRRRR.',
    '.RRRRRRRR.',
    '..RRRRRR..',
    '...RRRR...',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final cell = (size.shortestSide * 0.018).clamp(4.0, 9.0);
    final cols = _sprite.first.length;
    final rows = _sprite.length;
    final originX = size.width - (cols * cell) - 28;
    final originY = size.height - (rows * cell) - 24;
    final bodyPaint = Paint()..color = theme.accentColor.withValues(alpha: 0.14);
    final stemPaint = Paint()..color = theme.mutedColor.withValues(alpha: 0.18);
    for (var r = 0; r < rows; r++) {
      final line = _sprite[r];
      for (var c = 0; c < cols; c++) {
        final ch = line[c];
        if (ch == '.') continue;
        canvas.drawRect(
          Rect.fromLTWH(originX + c * cell, originY + r * cell, cell - 1, cell - 1),
          ch == 'R' ? bodyPaint : stemPaint,
        );
      }
    }
  }
}

class _CyberpunkBackdropPainter extends _ThemeBackdropPainter {
  const _CyberpunkBackdropPainter(super.theme);

  static const List<double> _heights = [
    0.10, 0.18, 0.13, 0.24, 0.15, 0.29, 0.16, 0.11,
    0.22, 0.14, 0.26, 0.19, 0.12, 0.21, 0.15, 0.09,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final scanPaint = Paint()
      ..color = theme.accentColor.withValues(alpha: 0.04)
      ..strokeWidth = 1;
    for (double y = 0; y < size.height; y += 6) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), scanPaint);
    }
    final buildingPaint = Paint()
      ..color = theme.accentColor.withValues(alpha: 0.07);
    final rimPaint = Paint()
      ..color = theme.accentColor.withValues(alpha: 0.20)
      ..strokeWidth = 1;
    final barWidth = size.width / _heights.length;
    for (var i = 0; i < _heights.length; i++) {
      final h = size.height * _heights[i];
      final left = i * barWidth;
      final top = size.height - h;
      canvas.drawRect(Rect.fromLTWH(left + 2, top, barWidth - 4, h), buildingPaint);
      canvas.drawLine(Offset(left + 2, top), Offset(left + barWidth - 2, top), rimPaint);
    }
  }
}

class _ViceBackdropPainter extends _ThemeBackdropPainter {
  const _ViceBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    final horizonY = size.height * 0.72;
    final radius = (size.shortestSide * 0.30).clamp(60.0, 180.0);
    final center = Offset(size.width * 0.5, horizonY - radius * 0.22);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, horizonY));
    canvas.drawCircle(center, radius, Paint()..color = theme.accentColor.withValues(alpha: 0.14));
    final cutPaint = Paint()..color = theme.backgroundColor;
    for (var i = 0; i < 6; i++) {
      final bandTop = center.dy + radius * (0.05 + i * 0.15);
      canvas.drawRect(
        Rect.fromLTWH(center.dx - radius - 2, bandTop, (radius + 2) * 2, 2.0 + i * 2.2),
        cutPaint,
      );
    }
    canvas.restore();
    canvas.drawLine(
      Offset(0, horizonY),
      Offset(size.width, horizonY),
      Paint()
        ..color = theme.accentColor.withValues(alpha: 0.24)
        ..strokeWidth = 1,
    );
  }
}

class _NorseBackdropPainter extends _ThemeBackdropPainter {
  const _NorseBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = theme.accentColor.withValues(alpha: 0.20)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25;
    final rule = Paint()
      ..color = theme.mutedColor.withValues(alpha: 0.16)
      ..strokeWidth = 1;
    _drawBand(canvas, size.width, 10, 14, stroke, rule);
    _drawBand(canvas, size.width, size.height - 24, 14, stroke, rule);
  }

  void _drawBand(Canvas canvas, double width, double top, double height, Paint stroke, Paint rule) {
    final bottom = top + height;
    final mid = top + height / 2;
    canvas.drawLine(Offset(0, top), Offset(width, top), rule);
    canvas.drawLine(Offset(0, bottom), Offset(width, bottom), rule);
    const step = 24.0;
    final upper = Path();
    final lower = Path();
    for (double x = -step; x < width + step; x += step) {
      upper..moveTo(x, mid)..lineTo(x + step * 0.5, top + 2)..lineTo(x + step, mid);
      lower..moveTo(x, mid)..lineTo(x + step * 0.5, bottom - 2)..lineTo(x + step, mid);
    }
    canvas.drawPath(upper, stroke);
    canvas.drawPath(lower, stroke);
  }
}

class _EightiesBackdropPainter extends _ThemeBackdropPainter {
  const _EightiesBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    final horizonY = size.height * 0.66;
    final vanish = Offset(size.width * 0.5, horizonY);
    final gridPaint = Paint()..color = theme.accentColor.withValues(alpha: 0.16)..strokeWidth = 1;
    canvas.drawLine(Offset(0, horizonY), Offset(size.width, horizonY), Paint()..color = theme.accentColor.withValues(alpha: 0.30)..strokeWidth = 1.25);
    final floorHeight = size.height - horizonY;
    for (var i = 1; i <= 8; i++) {
      final t = i / 8;
      final y = horizonY + floorHeight * (t * t);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    for (var i = -12; i <= 12; i++) {
      canvas.drawLine(vanish, Offset(vanish.dx + i * (size.width / 8), size.height), gridPaint);
    }
  }
}

class _CitadelBackdropPainter extends _ThemeBackdropPainter {
  const _CitadelBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    final pillarPaint = Paint()..color = const Color(0xFF000000).withValues(alpha: 0.24);
    final edgePaint = Paint()..color = theme.digitColor.withValues(alpha: 0.08)..strokeWidth = 1;
    final w = 36.0;
    final leftX = size.width * 0.07;
    final rightX = size.width - size.width * 0.07 - w;
    canvas.drawRect(Rect.fromLTWH(leftX, 0, w, size.height), pillarPaint);
    canvas.drawLine(Offset(leftX + w, 0), Offset(leftX + w, size.height), edgePaint);
    canvas.drawRect(Rect.fromLTWH(rightX, 0, w, size.height), pillarPaint);
    canvas.drawLine(Offset(rightX, 0), Offset(rightX, size.height), edgePaint);
    // Warm ember anchor (flat rings, no blur)
    final center = Offset(size.width * 0.5, size.height * 0.88);
    canvas.drawCircle(center, 96, Paint()..color = theme.accentColor.withValues(alpha: 0.08));
    canvas.drawCircle(center, 54, Paint()..color = theme.accentColor.withValues(alpha: 0.12));
    canvas.drawLine(
      Offset(center.dx - 14, center.dy - 4),
      Offset(center.dx + 14, center.dy - 4),
      Paint()..color = theme.accentColor.withValues(alpha: 0.4)..strokeWidth = 2.5,
    );
    canvas.drawLine(
      Offset(center.dx - 2, center.dy - 4),
      Offset(center.dx + 4, center.dy - 44),
      Paint()..color = theme.accentColor.withValues(alpha: 0.5)..strokeWidth = 3.5..strokeCap = StrokeCap.round,
    );
  }
}

class _HollowBackdropPainter extends _ThemeBackdropPainter {
  const _HollowBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    final archPaint = Paint()
      ..color = theme.accentColor.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25;
    final archRect = Rect.fromCenter(
      center: Offset(size.width * 0.5, size.height * 0.60),
      width: size.width * 0.62,
      height: size.height * 0.96,
    );
    canvas.drawArc(archRect, math.pi, math.pi, false, archPaint);
    const spores = [
      Offset(0.18, 0.32),
      Offset(0.28, 0.64),
      Offset(0.78, 0.28),
      Offset(0.69, 0.58),
      Offset(0.14, 0.72),
    ];
    for (final s in spores) {
      canvas.drawCircle(
        Offset(size.width * s.dx, size.height * s.dy),
        3,
        Paint()..color = theme.accentColor.withValues(alpha: 0.40),
      );
    }
  }
}

class _LabBackdropPainter extends _ThemeBackdropPainter {
  const _LabBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.035)..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 44) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += 44) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    canvas.drawOval(
      Rect.fromCenter(center: Offset(10, size.height * 0.5), width: 120, height: 190),
      Paint()
        ..color = theme.accentColor.withValues(alpha: 0.42)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(size.width - 10, size.height * 0.5), width: 120, height: 190),
      Paint()
        ..color = const Color(0xFFFB923C).withValues(alpha: 0.42)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
  }
}

class _DuneBackdropPainter extends _ThemeBackdropPainter {
  const _DuneBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      Offset(size.width * 0.5, 0),
      Offset(size.width * 0.5, size.height * 0.66),
      Paint()..color = theme.accentColor.withValues(alpha: 0.25)..strokeWidth = 1,
    );
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.24),
      44,
      Paint()
        ..color = theme.accentColor.withValues(alpha: 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    final back = Path()
      ..moveTo(0, size.height * 0.78)
      ..quadraticBezierTo(size.width * 0.35, size.height * 0.60, size.width, size.height * 0.76)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(back, Paint()..color = theme.accentColor.withValues(alpha: 0.14));
    final front = Path()
      ..moveTo(0, size.height * 0.88)
      ..quadraticBezierTo(size.width * 0.65, size.height * 0.66, size.width, size.height * 0.84)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(front, Paint()..color = const Color(0xFF140C08).withValues(alpha: 0.72));
  }
}

class _TerminalBackdropPainter extends _ThemeBackdropPainter {
  const _TerminalBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    final scan = Paint()..color = theme.accentColor.withValues(alpha: 0.06)..strokeWidth = 1;
    for (double y = 0; y < size.height; y += 5) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), scan);
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(14, 14, size.width - 28, size.height - 28), const Radius.circular(10)),
      Paint()
        ..color = theme.accentColor.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }
}

class _ArcadeBackdropPainter extends _ThemeBackdropPainter {
  const _ArcadeBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    const stars = [
      (0.10, 0.18, Color(0xFFFFF5D6)),
      (0.22, 0.40, Color(0xFF38BDF8)),
      (0.35, 0.14, Color(0xFFFF4FD8)),
      (0.85, 0.22, Color(0xFFFFF5D6)),
      (0.72, 0.36, Color(0xFF38BDF8)),
      (0.88, 0.70, Color(0xFFFF4FD8)),
    ];
    for (final s in stars) {
      canvas.drawRect(Rect.fromLTWH(size.width * s.$1, size.height * s.$2, 3, 3), Paint()..color = s.$3);
    }
    canvas.drawLine(
      Offset(0, size.height * 0.78),
      Offset(size.width, size.height * 0.78),
      Paint()..color = theme.accentColor.withValues(alpha: 0.35)..strokeWidth = 2,
    );
    canvas.drawLine(
      Offset(0, size.height * 0.81),
      Offset(size.width, size.height * 0.81),
      Paint()..color = const Color(0xFF38BDF8).withValues(alpha: 0.35)..strokeWidth = 1,
    );
  }
}

class _HandheldBackdropPainter extends _ThemeBackdropPainter {
  const _HandheldBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    final dot = Paint()..color = theme.digitColor.withValues(alpha: 0.12);
    for (double y = 8; y < size.height; y += 12) {
      for (double x = 8; x < size.width; x += 12) {
        canvas.drawCircle(Offset(x, y), 1, dot);
      }
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(12, 12, size.width - 24, size.height - 24), const Radius.circular(6)),
      Paint()
        ..color = theme.digitColor.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }
}

class _CassetteBackdropPainter extends _ThemeBackdropPainter {
  const _CassetteBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    final ring = Paint()
      ..color = theme.digitColor.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(Offset(size.width * 0.15, size.height * 0.5), 48, ring);
    canvas.drawCircle(Offset(size.width * 0.85, size.height * 0.5), 48, ring);
    canvas.drawCircle(Offset(size.width * 0.15, size.height * 0.5), 14, ring);
    canvas.drawCircle(Offset(size.width * 0.85, size.height * 0.5), 14, ring);
    const heights = [8.0, 14.0, 18.0, 14.0, 8.0];
    final startX = size.width * 0.5 - 20;
    for (var i = 0; i < heights.length; i++) {
      canvas.drawRect(
        Rect.fromLTWH(startX + i * 9, size.height * 0.82 - heights[i], 3, heights[i]),
        Paint()..color = i == 2 ? theme.accentColor.withValues(alpha: 0.55) : theme.digitColor.withValues(alpha: 0.30),
      );
    }
  }
}

class _RainBackdropPainter extends _ThemeBackdropPainter {
  const _RainBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    final drop = Paint()..color = theme.accentColor.withValues(alpha: 0.14)..strokeWidth = 1.2;
    for (double x = -size.height; x < size.width + size.height; x += 34) {
      canvas.drawLine(Offset(x, 0), Offset(x - size.height * 0.3, size.height), drop);
    }
  }
}

class _ZenBackdropPainter extends _ThemeBackdropPainter {
  const _ZenBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      Offset(size.width * 0.89, size.height * 0.78),
      28,
      Paint()
        ..color = theme.accentColor.withValues(alpha: 0.48)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawLine(
      Offset(size.width * 0.08, size.height * 0.20),
      Offset(size.width * 0.18, size.height * 0.20),
      Paint()..color = theme.digitColor.withValues(alpha: 0.16)..strokeWidth = 1,
    );
  }
}

class _MistBackdropPainter extends _ThemeBackdropPainter {
  const _MistBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    final ridge1 = Path()
      ..moveTo(0, size.height * 0.82)
      ..lineTo(size.width * 0.18, size.height * 0.64)
      ..lineTo(size.width * 0.36, size.height * 0.78)
      ..lineTo(size.width * 0.56, size.height * 0.58)
      ..lineTo(size.width * 0.78, size.height * 0.74)
      ..lineTo(size.width, size.height * 0.62)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(ridge1, Paint()..color = const Color(0xFF1C2824).withValues(alpha: 0.75));
    final ridge2 = Path()
      ..moveTo(0, size.height * 0.90)
      ..lineTo(size.width * 0.24, size.height * 0.74)
      ..lineTo(size.width * 0.44, size.height * 0.84)
      ..lineTo(size.width * 0.68, size.height * 0.70)
      ..lineTo(size.width, size.height * 0.80)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(ridge2, Paint()..color = const Color(0xFF16201D).withValues(alpha: 0.90));
  }
}

class _CandleBackdropPainter extends _ThemeBackdropPainter {
  const _CandleBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    canvas.drawCircle(
      center,
      110,
      Paint()
        ..color = theme.accentColor.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    canvas.drawCircle(
      center,
      160,
      Paint()
        ..color = theme.accentColor.withValues(alpha: 0.12)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }
}
