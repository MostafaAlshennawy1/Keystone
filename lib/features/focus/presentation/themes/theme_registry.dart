import 'package:flutter/rendering.dart';

import '../../domain/entities/focus_theme_spec.dart';

typedef _ThemePainterBuilder = CustomPainter Function(FocusThemeSpec theme);

/// Singleton registry of built-in focus screen themes and their backdrop painters.
class ThemeRegistry {
  ThemeRegistry._();

  static final ThemeRegistry instance = ThemeRegistry._();

  factory ThemeRegistry() => instance;

  static const FocusThemeSpec pomodoro = FocusThemeSpec(
    id: 'pomodoro',
    displayName: 'Pomodoro',
    backgroundColor: Color(0xFF0D0D0E),
    digitColor: Color(0xFFF2EFE9),
    accentColor: Color(0xFFE05A2B),
    mutedColor: Color(0xFF8C8984),
    unlockId: null,
  );

  static const FocusThemeSpec cyberpunk = FocusThemeSpec(
    id: 'cyberpunk',
    displayName: 'Cyberpunk',
    backgroundColor: Color(0xFF07090B),
    digitColor: Color(0xFFE8FF3A),
    accentColor: Color(0xFFE8FF3A),
    mutedColor: Color(0xFF6B7770),
    unlockId: null,
  );

  static const FocusThemeSpec vice = FocusThemeSpec(
    id: 'vice',
    displayName: 'Vice',
    backgroundColor: Color(0xFF1A0B2E),
    digitColor: Color(0xFFF7D9E3),
    accentColor: Color(0xFFFF5E7E),
    mutedColor: Color(0xFF9C7AA0),
    unlockId: null,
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

  static const List<FocusThemeSpec> _themes = [
    pomodoro,
    cyberpunk,
    vice,
    norse,
    eighties,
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

/// Minimal geometric pixel tomato motif anchored quietly in the lower corner.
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

/// Subtle horizontal scanlines and a low geometric skyline silhouette.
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
      canvas.drawRect(
        Rect.fromLTWH(left + 2, top, barWidth - 4, h),
        buildingPaint,
      );
      canvas.drawLine(
        Offset(left + 2, top),
        Offset(left + barWidth - 2, top),
        rimPaint,
      );
    }
  }
}

/// Geometric banded horizon sun with clean negative-space horizontal cuts.
class _ViceBackdropPainter extends _ThemeBackdropPainter {
  const _ViceBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    final horizonY = size.height * 0.72;
    final radius = (size.shortestSide * 0.30).clamp(60.0, 180.0);
    final center = Offset(size.width * 0.5, horizonY - radius * 0.22);

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, horizonY));

    final sunPaint = Paint()..color = theme.accentColor.withValues(alpha: 0.14);
    canvas.drawCircle(center, radius, sunPaint);

    final cutPaint = Paint()..color = theme.backgroundColor;
    for (var i = 0; i < 6; i++) {
      final bandTop = center.dy + radius * (0.05 + i * 0.15);
      final bandHeight = 2.0 + i * 2.2;
      canvas.drawRect(
        Rect.fromLTWH(
          center.dx - radius - 2,
          bandTop,
          (radius + 2) * 2,
          bandHeight,
        ),
        cutPaint,
      );
    }
    canvas.restore();

    final horizonPaint = Paint()
      ..color = theme.accentColor.withValues(alpha: 0.24)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, horizonY),
      Offset(size.width, horizonY),
      horizonPaint,
    );
  }
}

/// Interlaced geometric border bands along the top and bottom edges.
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

  void _drawBand(
    Canvas canvas,
    double width,
    double top,
    double height,
    Paint stroke,
    Paint rule,
  ) {
    final bottom = top + height;
    final mid = top + height / 2;
    canvas.drawLine(Offset(0, top), Offset(width, top), rule);
    canvas.drawLine(Offset(0, bottom), Offset(width, bottom), rule);

    const step = 24.0;
    final upper = Path();
    final lower = Path();
    for (double x = -step; x < width + step; x += step) {
      upper
        ..moveTo(x, mid)
        ..lineTo(x + step * 0.5, top + 2)
        ..lineTo(x + step, mid);
      lower
        ..moveTo(x, mid)
        ..lineTo(x + step * 0.5, bottom - 2)
        ..lineTo(x + step, mid);
    }
    canvas.drawPath(upper, stroke);
    canvas.drawPath(lower, stroke);
  }
}

/// Clean perspective grid floor receding to a centered horizon.
class _EightiesBackdropPainter extends _ThemeBackdropPainter {
  const _EightiesBackdropPainter(super.theme);

  @override
  void paint(Canvas canvas, Size size) {
    final horizonY = size.height * 0.66;
    final vanish = Offset(size.width * 0.5, horizonY);

    final gridPaint = Paint()
      ..color = theme.accentColor.withValues(alpha: 0.16)
      ..strokeWidth = 1;
    final horizonPaint = Paint()
      ..color = theme.accentColor.withValues(alpha: 0.30)
      ..strokeWidth = 1.25;

    canvas.drawLine(
      Offset(0, horizonY),
      Offset(size.width, horizonY),
      horizonPaint,
    );

    const horizontalLines = 8;
    final floorHeight = size.height - horizonY;
    for (var i = 1; i <= horizontalLines; i++) {
      final t = i / horizontalLines;
      final y = horizonY + floorHeight * (t * t);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    const verticalSpokes = 12;
    for (var i = -verticalSpokes; i <= verticalSpokes; i++) {
      final bottomX = vanish.dx + i * (size.width / 8);
      canvas.drawLine(vanish, Offset(bottomX, size.height), gridPaint);
    }
  }
}
