import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../focus/presentation/themes/theme_registry.dart';
import '../../domain/unlock_evaluator.dart';

/// Read-only visual preview sheet shown when tapping any tier unlock or shop
/// item in [UnlocksPage], letting users see what an item looks like before
/// spending points or reaching the required rating.
class UnlockPreviewSheet extends StatelessWidget {
  const UnlockPreviewSheet({
    super.key,
    required this.item,
    required this.isUnlocked,
    this.isOwned = false,
    this.ownCost,
    this.canAffordRent = false,
    this.canAffordOwn = false,
    this.onRent,
    this.onOwn,
  });

  final UnlockItem item;
  final bool isUnlocked;
  final bool isOwned;
  final int? ownCost;
  final bool canAffordRent;
  final bool canAffordOwn;
  final VoidCallback? onRent;
  final VoidCallback? onOwn;

  static Future<void> show(
    BuildContext context, {
    required UnlockItem item,
    required bool isUnlocked,
    bool isOwned = false,
    int? ownCost,
    bool canAffordRent = false,
    bool canAffordOwn = false,
    VoidCallback? onRent,
    VoidCallback? onOwn,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => UnlockPreviewSheet(
        item: item,
        isUnlocked: isUnlocked,
        isOwned: isOwned,
        ownCost: ownCost,
        canAffordRent: canAffordRent,
        canAffordOwn: canAffordOwn,
        onRent: onRent,
        onOwn: onOwn,
      ),
    );
  }

  String _descriptionFor(String id) {
    switch (id) {
      case 'theme.norse':
      case 'theme.rental.norse':
        return 'Stoic charcoal slate backdrop with rune accents and warm ember glow for the Focus timer.';
      case 'theme.eighties':
      case 'theme.rental.eighties':
        return 'Retro teal & crimson chromatic split Focus timer inspired by classic synth displays.';
      case 'theme.citadel':
        return 'Warm forge ember and dark stone backdrop built for disciplined focus blocks.';
      case 'theme.terminal':
        return 'Classic amber phosphor CRT display with crisp monospace contrast.';
      case 'theme.rain':
        return 'Calm blue-slate rainfall backdrop designed for quiet, steady focus.';
      case 'theme.rental.arcade':
        return 'Starry indigo cabinet aesthetic with bright magenta highlights.';
      case 'theme.rental.dune':
        return 'Sun-warmed desert gold horizon palette for long afternoon sessions.';
      case 'theme.rental.candle':
        return 'Soft amber candlelight tone for distraction-free night work.';
      case 'sound.crystal':
        return 'Glassy harmonic bell overtones with delicate decay for task & reminder cues.';
      case 'sound.wood':
        return 'Soft marimba-like wooden percussive taps for calm notifications.';
      case 'sound.retro8bit':
        return 'Square-wave chiptune blips and short arpeggios inspired by classic handhelds.';
      case 'sound.analog':
        return 'Mechanical detent snap paired with a warm analog bell chime.';
      case 'widget.streak':
        return 'Compact home-screen widget displaying your live streak count and weekly freeze protection.';
      case 'widget.ring':
        return 'Circular daily goal widget showing today\'s focused hours and completion percentage at a glance.';
      case 'focus.dim':
        return 'Lowers ambient chrome luminance during deep work blocks for late-night focus.';
      case 'focus.grain':
        return 'Adds a subtle film-grain texture over Focus timer backgrounds.';
      case 'badge.frame':
        return 'Refined double-line frame around your Rank pill on the Home header.';
      case 'widget.accent':
        return 'High-contrast accent styling pack for home-screen widgets.';
      case 'block.25':
        return 'Classic 25-minute Pomodoro sprint preset for quick momentum.';
      case 'block.90':
        return 'Extended 90-minute ultradian deep-work block preset.';
      default:
        return 'Visual preview of this Keystone unlock item.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final hairline = theme.dividerColor;

    final statusText = isOwned
        ? 'Owned'
        : isUnlocked
        ? 'Unlocked'
        : item.kind == UnlockItem.kindTier && item.requiredRating != null
        ? 'Preview only · Requires ${item.requiredRating} rating'
        : 'Preview only · ${item.costPoints} pts (${item.rentalDays ?? 7}d rental)';

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: hairline),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: hairline,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close preview',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: cs.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: hairline),
              ),
              child: Text(
                statusText,
                style: TextStyle(
                  color: cs.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 16),
            _PreviewCanvas(itemId: item.id),
            const SizedBox(height: 14),
            Text(
              _descriptionFor(item.id),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 18),
            if (item.kind == UnlockItem.kindShop && !isOwned)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: canAffordRent && onRent != null
                          ? () {
                              Navigator.of(context).pop();
                              onRent!();
                            }
                          : null,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        shape: const StadiumBorder(),
                      ),
                      child: Text('Rent · ${item.costPoints} pts'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: canAffordOwn && onOwn != null
                          ? () {
                              Navigator.of(context).pop();
                              onOwn!();
                            }
                          : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: cs.primary,
                        foregroundColor: cs.onPrimary,
                        minimumSize: const Size(0, 44),
                        shape: const StadiumBorder(),
                      ),
                      child: Text(
                        ownCost != null ? 'Own · $ownCost pts' : 'Own',
                      ),
                    ),
                  ),
                ],
              )
            else
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                style: FilledButton.styleFrom(
                  backgroundColor: cs.primary,
                  foregroundColor: cs.onPrimary,
                  minimumSize: const Size(0, 44),
                  shape: const StadiumBorder(),
                ),
                child: const Text('Close Preview'),
              ),
          ],
        ),
      ),
    );
  }
}

class _PreviewCanvas extends StatelessWidget {
  const _PreviewCanvas({required this.itemId});

  final String itemId;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hairline = Theme.of(context).dividerColor;

    if (itemId == 'theme.norse' || itemId == 'theme.rental.norse') {
      return _focusThemePreview('norse');
    }
    if (itemId == 'theme.eighties' || itemId == 'theme.rental.eighties') {
      return _focusThemePreview('eighties');
    }
    if (itemId == 'theme.citadel') {
      return _focusThemePreview('citadel');
    }
    if (itemId == 'theme.terminal') {
      return _focusThemePreview('terminal');
    }
    if (itemId == 'theme.rain') {
      return _focusThemePreview('rain');
    }
    if (itemId == 'theme.rental.arcade') {
      return _focusThemePreview('arcade');
    }
    if (itemId == 'theme.rental.dune') {
      return _focusThemePreview('dune');
    }
    if (itemId == 'theme.rental.candle') {
      return _focusThemePreview('candle');
    }
    if (itemId.startsWith('sound.')) {
      return _soundPackPreview(itemId, cs, hairline);
    }
    if (itemId == 'widget.streak') {
      return _streakWidgetPreview(cs, hairline);
    }
    if (itemId == 'widget.ring') {
      return _ringWidgetPreview(cs, hairline);
    }
    if (itemId == 'badge.frame') {
      return _badgeFramePreview(cs, hairline);
    }
    if (itemId == 'block.25' || itemId == 'block.90') {
      return _blockPresetPreview(itemId == 'block.25' ? '25m' : '90m', cs, hairline);
    }

    return Container(
      height: 150,
      decoration: BoxDecoration(
        color: const Color(0xFF0D0D0E),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: hairline),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '49 : 52',
              style: TextStyle(
                color: itemId == 'focus.dim'
                    ? const Color(0xFFF2EFE9).withValues(alpha: 0.45)
                    : const Color(0xFFF2EFE9),
                fontFamily: 'monospace',
                fontSize: 40,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              itemId == 'focus.dim'
                  ? 'DIM MODE PREVIEW'
                  : itemId == 'focus.grain'
                  ? 'GRAIN OVERLAY PREVIEW'
                  : 'WIDGET ACCENT PREVIEW',
              style: const TextStyle(
                color: Color(0xFF8E8C88),
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _focusThemePreview(String themeId) {
    final spec = ThemeRegistry.instance.byId(themeId);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: 164,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: spec.backgroundColor,
              child: CustomPaint(
                painter: ThemeRegistry.instance.painterFor(themeId),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        'FOCUS · ${spec.displayName.toUpperCase()}',
                        style: TextStyle(
                          color: spec.mutedColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.3,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '50m',
                        style: TextStyle(
                          color: spec.digitColor.withValues(alpha: 0.8),
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        '49 : 52',
                        style: TextStyle(
                          color: spec.digitColor,
                          fontFamily: 'monospace',
                          fontSize: 44,
                          fontWeight: FontWeight.w700,
                          shadows: spec.digitShadows,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                  LinearProgressIndicator(
                    value: 0.32,
                    minHeight: 2,
                    backgroundColor: spec.mutedColor.withValues(alpha: 0.25),
                    valueColor: AlwaysStoppedAnimation<Color>(spec.accentColor),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _streakWidgetPreview(ColorScheme cs, Color hairline) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'KEYSTONE · STREAK WIDGET',
            style: TextStyle(
              color: cs.onSurfaceVariant,
              fontSize: 10,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.3,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                '14',
                style: TextStyle(
                  color: cs.onSurface,
                  fontSize: 36,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'day streak',
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 14),
              ),
              const Spacer(),
              for (var i = 0; i < 7; i++) ...[
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i == 5
                        ? cs.onSurfaceVariant.withValues(alpha: 0.25)
                        : cs.primary,
                  ),
                ),
                if (i < 6) const SizedBox(width: 5),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _ringWidgetPreview(ColorScheme cs, Color hairline) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: hairline),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            height: 56,
            child: CustomPaint(
              painter: _MiniRingPainter(
                progress: 0.67,
                trackColor: hairline,
                fillColor: cs.primary,
              ),
              child: Center(
                child: Text(
                  '67%',
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'FOCUSED TODAY',
                style: TextStyle(
                  color: cs.onSurfaceVariant,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '3h 20m / 5h',
                style: TextStyle(
                  color: cs.onSurface,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _badgeFramePreview(ColorScheme cs, Color hairline) {
    return Container(
      height: 120,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: hairline),
      ),
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: cs.primary, width: 1.5),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: cs.primary.withValues(alpha: 0.4)),
              color: cs.surface,
            ),
            child: Text(
              'Specialist · 1,240',
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _blockPresetPreview(String label, ColorScheme cs, Color hairline) {
    return Container(
      height: 110,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: hairline),
      ),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: BoxDecoration(
            color: cs.primary,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '$label Focus Block',
            style: TextStyle(
              color: cs.onPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  Widget _soundPackPreview(String itemId, ColorScheme cs, Color hairline) {
    final label = switch (itemId) {
      'sound.crystal' => 'CRYSTAL PING · HARMONIC BELL',
      'sound.wood' => 'WARM WOOD · MARIMBA TAP',
      'sound.retro8bit' => 'RETRO 8-BIT · SQUARE CHIPTUNE',
      'sound.analog' => 'ANALOG CLICK · MECHANICAL DETENT',
      _ => 'SOUND PACK PREVIEW',
    };
    const heights = <double>[14, 28, 42, 22, 50, 34, 18, 44, 30, 16, 36, 20];
    return Container(
      height: 126,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF0D0D0E),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: hairline),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < heights.length; i++) ...[
                Container(
                  width: 5,
                  height: heights[i],
                  decoration: BoxDecoration(
                    color: i.isEven
                        ? const Color(0xFFF2EFE9)
                        : const Color(0xFF8E8C88),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                if (i < heights.length - 1) const SizedBox(width: 6),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF8E8C88),
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniRingPainter extends CustomPainter {
  const _MiniRingPainter({
    required this.progress,
    required this.trackColor,
    required this.fillColor,
  });

  final double progress;
  final Color trackColor;
  final Color fillColor;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 5.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - stroke) / 2;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress.clamp(0.0, 1.0),
      false,
      Paint()
        ..color = fillColor
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _MiniRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.fillColor != fillColor;
}
