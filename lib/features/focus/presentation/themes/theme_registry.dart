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
    showPixelTomato: true,
  );

  static const FocusThemeSpec cyberpunk = FocusThemeSpec(
    id: 'cyberpunk',
    displayName: 'Cyberpunk',
    backgroundColor: Color(0xFF07090B),
    digitColor: Color(0xFFE8FF3A),
    accentColor: Color(0xFFE8FF3A),
    mutedColor: Color(0xFF6B7770),
    digitShadows: [
      Shadow(color: Color(0xB300F0FF), offset: Offset(-2.5, 0)),
      Shadow(color: Color(0xB3FF005C), offset: Offset(2.5, 0)),
    ],
  );

  static const FocusThemeSpec vice = FocusThemeSpec(
    id: 'vice',
    displayName: 'Vice',
    backgroundColor: Color(0xFF1A0B2E),
    backgroundGradientEnd: Color(0xFF3B0F3F),
    digitColor: Color(0xFFF7D9E3),
    accentColor: Color(0xFFFF5E7E),
    mutedColor: Color(0xFF9C7AA0),
    digitShadows: [
      Shadow(color: Color(0x8CFF5E7E), offset: Offset(0, 3), blurRadius: 16),
    ],
  );

  static const FocusThemeSpec norse = FocusThemeSpec(
    id: 'norse',
    displayName: 'Norse',
    backgroundColor: Color(0xFF161719),
    digitColor: Color(0xFFE9E2D6),
    accentColor: Color(0xFFB4432A),
    mutedColor: Color(0xFF87837B),
    unlockId: 'theme.norse',
    digitShadows: [
      Shadow(color: Color(0x66B4432A), offset: Offset(0, 2), blurRadius: 14),
    ],
  );

  static const FocusThemeSpec eighties = FocusThemeSpec(
    id: 'eighties',
    displayName: 'Eighties',
    backgroundColor: Color(0xFF07171A),
    digitColor: Color(0xFFF4EFE6),
    accentColor: Color(0xFF2DD4BF),
    mutedColor: Color(0xFF67898E),
    unlockId: 'theme.eighties',
    digitShadows: [
      Shadow(color: Color(0x992DD4BF), offset: Offset(-2.5, 0)),
      Shadow(color: Color(0x99E05263), offset: Offset(2.5, 0)),
    ],
  );

  // --- Games (4) ---
  static const FocusThemeSpec citadel = FocusThemeSpec(
    id: 'citadel',
    displayName: 'Citadel',
    backgroundColor: Color(0xFF110E0D),
    digitColor: Color(0xFFF3E5CE),
    accentColor: Color(0xFFD97724),
    mutedColor: Color(0xFF8A7B6D),
    unlockId: 'theme.citadel',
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
    unlockId: 'theme.dune',
  );

  // --- Retro (4) ---
  static const FocusThemeSpec terminal = FocusThemeSpec(
    id: 'terminal',
    displayName: 'Amber CRT',
    backgroundColor: Color(0xFF0A0804),
    digitColor: Color(0xFFFFB000),
    accentColor: Color(0xFFFFB000),
    mutedColor: Color(0xFF8C6200),
    unlockId: 'theme.terminal',
  );

  static const FocusThemeSpec arcade = FocusThemeSpec(
    id: 'arcade',
    displayName: 'Star Arcade',
    backgroundColor: Color(0xFF0E0A24),
    digitColor: Color(0xFFFFF5D6),
    accentColor: Color(0xFFFF4FD8),
    mutedColor: Color(0xFF7E76A8),
    unlockId: 'theme.arcade',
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
    unlockId: 'theme.rain',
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
    unlockId: 'theme.candle',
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

  @override
  void paint(Canvas canvas, Size size) {
    // Centered pixel tomato is rendered as a widget above the countdown.
    // Keep the backdrop calm with a subtle warm horizon hairline.
    final hairline = Paint()
      ..color = theme.accentColor.withValues(alpha: 0.08)
      ..strokeWidth = 1;
    final y = size.height * 0.78;
    canvas.drawLine(
      Offset(size.width * 0.12, y),
      Offset(size.width * 0.88, y),
      hairline,
    );
  }
}

class _CyberpunkBackdropPainter extends _ThemeBackdropPainter {
  const _CyberpunkBackdropPainter(super.theme);

  static const List<double> _heights = [
    0.12, 0.21, 0.15, 0.27, 0.18, 0.32, 0.19, 0.13,
    0.25, 0.16, 0.29, 0.22, 0.14, 0.24, 0.17, 0.11,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final scanPaint = Paint()
      ..color = theme.accentColor.withValues(alpha: 0.045)
      ..strokeWidth = 1;
    for (double y = 0; y < size.height; y += 5) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), scanPaint);
    }

    final buildingPaint = Paint()
      ..color = theme.accentColor.withValues(alpha: 0.075);
    final innerWindowPaint = Paint()
      ..color = const Color(0xFF00F0FF).withValues(alpha: 0.09);
    final glowTopPaint = Paint()
      ..color = theme.accentColor.withValues(alpha: 0.55)
      ..strokeWidth = 2;
    final rimAccentPaint = Paint()
      ..color = const Color(0xFF00F0FF).withValues(alpha: 0.35)
      ..strokeWidth = 1.5;

    final barWidth = size.width / _heights.length;
    for (var i = 0; i < _heights.length; i++) {
      final h = size.height * _heights[i];
      final left = i * barWidth + 2;
      final right = (i + 1) * barWidth - 2;
      final top = size.height - h;
      final rect = Rect.fromLTRB(left, top, right, size.height);
      canvas.drawRect(rect, buildingPaint);
      canvas.drawLine(
        Offset(left, top),
        Offset(right, top),
        i % 3 == 0 ? rimAccentPaint : glowTopPaint,
      );
      if (h > size.height * 0.20) {
        canvas.drawRect(
          Rect.fromLTWH(left + 4, top + 8, (right - left) - 8, 3),
          innerWindowPaint,
        );
      }
    }
  }
}

class _ViceBackdropPainter extends _ThemeBackdropPainter {
  const _ViceBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    final horizonY = size.height * 0.72;
    final radius = (size.shortestSide * 0.34).clamp(72.0, 210.0);
    final center = Offset(size.width * 0.5, horizonY - radius * 0.16);

    // Big centered banded sun with true negative-space cuts over the gradient.
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, horizonY));
    canvas.saveLayer(
      Rect.fromCenter(center: center, width: radius * 2.2, height: radius * 2.2),
      Paint(),
    );
    final sunShader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0xFFFFD166),
        Color(0xFFFF7A59),
        Color(0xFFFF4F8B),
      ],
    ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(
      center,
      radius,
      Paint()..shader = sunShader,
    );
    final cutPaint = Paint()..blendMode = BlendMode.clear;
    for (var i = 0; i < 6; i++) {
      final bandTop = center.dy + radius * (0.04 + i * 0.155);
      final bandHeight = 2.5 + i * 2.4;
      canvas.drawRect(
        Rect.fromLTWH(center.dx - radius - 4, bandTop, (radius + 4) * 2, bandHeight),
        cutPaint,
      );
    }
    canvas.restore();
    canvas.restore();

    // Dark foreground horizon (#120617) with thin pink border-top.
    canvas.drawRect(
      Rect.fromLTWH(0, horizonY, size.width, size.height - horizonY),
      Paint()..color = const Color(0xFF120617),
    );
    canvas.drawLine(
      Offset(0, horizonY),
      Offset(size.width, horizonY),
      Paint()
        ..color = theme.accentColor.withValues(alpha: 0.72)
        ..strokeWidth = 1.5,
    );
  }
}

class _NorseBackdropPainter extends _ThemeBackdropPainter {
  const _NorseBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    // Warm ember base glow band fading upward.
    final emberHeight = size.height * 0.28;
    final emberRect = Rect.fromLTWH(0, size.height - emberHeight, size.width, emberHeight);
    final emberShader = LinearGradient(
      begin: Alignment.bottomCenter,
      end: Alignment.topCenter,
      colors: [
        const Color(0xFFB4432A).withValues(alpha: 0.26),
        const Color(0xFFB4432A).withValues(alpha: 0.06),
        const Color(0x00B4432A),
      ],
      stops: const [0.0, 0.45, 1.0],
    ).createShader(emberRect);
    canvas.drawRect(emberRect, Paint()..shader = emberShader);

    // Left and right 38px vertical interlaced border columns.
    const colWidth = 38.0;
    final stroke = Paint()
      ..color = theme.accentColor.withValues(alpha: 0.34)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final knotStroke = Paint()
      ..color = theme.digitColor.withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    final rule = Paint()
      ..color = theme.mutedColor.withValues(alpha: 0.24)
      ..strokeWidth = 1;
    final colBg = Paint()..color = const Color(0xFF0E0F10).withValues(alpha: 0.45);

    _drawInterlacedColumn(canvas, 0, colWidth, size.height, colBg, stroke, knotStroke, rule);
    _drawInterlacedColumn(
      canvas,
      size.width - colWidth,
      colWidth,
      size.height,
      colBg,
      stroke,
      knotStroke,
      rule,
    );
  }

  void _drawInterlacedColumn(
    Canvas canvas,
    double left,
    double width,
    double height,
    Paint colBg,
    Paint stroke,
    Paint knotStroke,
    Paint rule,
  ) {
    final right = left + width;
    final midX = left + width * 0.5;
    final inset = 6.0;
    canvas.drawRect(Rect.fromLTWH(left, 0, width, height), colBg);
    canvas.drawLine(Offset(left, 0), Offset(left, height), rule);
    canvas.drawLine(Offset(right, 0), Offset(right, height), rule);
    canvas.drawLine(Offset(left + 3, 0), Offset(left + 3, height), knotStroke);
    canvas.drawLine(Offset(right - 3, 0), Offset(right - 3, height), knotStroke);

    const step = 36.0;
    final weaveA = Path();
    final weaveB = Path();
    for (double y = -step; y < height + step; y += step) {
      weaveA
        ..moveTo(midX, y)
        ..lineTo(left + inset, y + step * 0.5)
        ..lineTo(midX, y + step);
      weaveB
        ..moveTo(midX, y)
        ..lineTo(right - inset, y + step * 0.5)
        ..lineTo(midX, y + step);
    }
    canvas.drawPath(weaveA, stroke);
    canvas.drawPath(weaveB, stroke);
  }
}

class _EightiesBackdropPainter extends _ThemeBackdropPainter {
  const _EightiesBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    // Bottom 40% perspective grid floor.
    final horizonY = size.height * 0.60;
    final vanish = Offset(size.width * 0.5, horizonY);
    final floorHeight = size.height - horizonY;

    // Rose horizontal perspective lines.
    final horizontalPaint = Paint()
      ..color = const Color(0xFFE05263).withValues(alpha: 0.28)
      ..strokeWidth = 1;
    for (var i = 1; i <= 9; i++) {
      final t = i / 9;
      final y = horizonY + floorHeight * (t * t);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), horizontalPaint);
    }

    // Teal vertical perspective lines fanning from vanishing point.
    final verticalPaint = Paint()
      ..color = const Color(0xFF2DD4BF).withValues(alpha: 0.22)
      ..strokeWidth = 1;
    for (var i = -12; i <= 12; i++) {
      canvas.drawLine(
        vanish,
        Offset(vanish.dx + i * (size.width / 8), size.height),
        verticalPaint,
      );
    }

    // #8E1F2B top border along the horizon.
    canvas.drawLine(
      Offset(0, horizonY),
      Offset(size.width, horizonY),
      Paint()
        ..color = const Color(0xFF8E1F2B)
        ..strokeWidth = 2,
    );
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
