import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'weekly_card_exporter.dart';

/// Minimal monochrome Bone/Carbon modal bottom sheet displaying a shareable
/// **Keystone Weekly Card** wrapped in a [RepaintBoundary] for 3x PNG export
/// with a clipboard summary fallback.
class WeeklyFocusCardSheet extends StatefulWidget {
  const WeeklyFocusCardSheet({
    super.key,
    required this.weekLabel,
    required this.totalMinutes,
    required this.weeklyGoalMinutes,
    required this.streakDays,
    required this.completedTasks,
    this.activeThemeName,
  });

  final String weekLabel;
  final int totalMinutes;
  final int weeklyGoalMinutes;
  final int streakDays;
  final int completedTasks;
  final String? activeThemeName;

  static Future<void> show(
    BuildContext context, {
    required String weekLabel,
    required int totalMinutes,
    required int weeklyGoalMinutes,
    required int streakDays,
    required int completedTasks,
    String? activeThemeName,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetColor =
        isDark ? const Color(0xFF0E0E10) : const Color(0xFFF6F3ED);

    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: sheetColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => WeeklyFocusCardSheet(
        weekLabel: weekLabel,
        totalMinutes: totalMinutes,
        weeklyGoalMinutes: weeklyGoalMinutes,
        streakDays: streakDays,
        completedTasks: completedTasks,
        activeThemeName: activeThemeName,
      ),
    );
  }

  @override
  State<WeeklyFocusCardSheet> createState() => _WeeklyFocusCardSheetState();
}

class _WeeklyFocusCardSheetState extends State<WeeklyFocusCardSheet> {
  final GlobalKey _cardBoundaryKey = GlobalKey();
  bool _exporting = false;

  String _formatDuration(int minutes) {
    final safe = minutes < 0 ? 0 : minutes;
    final h = safe ~/ 60;
    final m = (safe % 60).toString().padLeft(2, '0');
    return '${h}h ${m}m';
  }

  String _formatGoalHours(int goalMinutes) {
    if (goalMinutes <= 0) return '0h';
    final hours = goalMinutes ~/ 60;
    final rem = goalMinutes % 60;
    if (rem == 0) return '${hours}h';
    return '${hours}h ${rem}m';
  }

  int get _goalPercent {
    if (widget.weeklyGoalMinutes <= 0) return 0;
    final safeMinutes = widget.totalMinutes < 0 ? 0 : widget.totalMinutes;
    return ((safeMinutes * 100) / widget.weeklyGoalMinutes).round();
  }

  String get _summaryText {
    final themeLine =
        (widget.activeThemeName != null && widget.activeThemeName!.trim().isNotEmpty)
            ? ' · ${widget.activeThemeName!.trim()}'
            : '';
    return 'Keystone Weekly Card (${widget.weekLabel}$themeLine)\n'
        'Focus: ${_formatDuration(widget.totalMinutes)} '
        'of ${_formatGoalHours(widget.weeklyGoalMinutes)} ($_goalPercent%)\n'
        'Streak: ${widget.streakDays}d · Tasks completed: ${widget.completedTasks}';
  }

  String get _filename {
    final slug = widget.weekLabel
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final suffix = slug.isEmpty ? 'week' : slug;
    return 'keystone-weekly-$suffix.png';
  }

  Future<void> _downloadCard() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final boundary = _cardBoundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        _showFeedback('Unable to capture card image.');
        return;
      }

      final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
      final byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();

      if (byteData == null) {
        _showFeedback('Unable to encode PNG image.');
        return;
      }

      final bytes = byteData.buffer.asUint8List();
      final saved = await exportWeeklyCardPng(bytes, _filename);
      if (saved) {
        _showFeedback('Downloaded $_filename');
      } else {
        await Clipboard.setData(ClipboardData(text: _summaryText));
        _showFeedback(
          'PNG download unavailable on this platform. Summary copied instead.',
        );
      }
    } catch (_) {
      _showFeedback('Could not export card right now.');
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  Future<void> _copySummary() async {
    await Clipboard.setData(ClipboardData(text: _summaryText));
    _showFeedback('Weekly summary copied to clipboard.');
  }

  void _showFeedback(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bone = isDark ? const Color(0xFFF2EFE9) : const Color(0xFF171614);
    final muted = isDark ? const Color(0xFF8E8C88) : const Color(0xFF6B6760);
    final divider = isDark ? const Color(0xFF242428) : const Color(0xFFDAD4C9);
    final surface = isDark ? const Color(0xFF141416) : const Color(0xFFECE8E0);

    final progress = widget.weeklyGoalMinutes > 0
        ? (widget.totalMinutes / widget.weeklyGoalMinutes).clamp(0.0, 1.0)
        : 0.0;
    final themeLabel = widget.activeThemeName?.trim();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: divider,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'SHAREABLE CARD',
                    style: TextStyle(
                      fontSize: 12,
                      letterSpacing: 1.6,
                      fontWeight: FontWeight.w500,
                      color: muted,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close, size: 20, color: muted),
                  tooltip: 'Close',
                ),
              ],
            ),
            const SizedBox(height: 8),
            RepaintBoundary(
              key: _cardBoundaryKey,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFF0E0E10),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFF26262A)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'KEYSTONE · WEEKLY CARD',
                          style: TextStyle(
                            fontSize: 10,
                            letterSpacing: 1.6,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF8E8C88),
                          ),
                        ),
                        if (themeLabel != null && themeLabel.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1A1A1E),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: const Color(0xFF2E2E34),
                              ),
                            ),
                            child: Text(
                              themeLabel.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 9,
                                letterSpacing: 1.2,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFC9C5BD),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      widget.weekLabel.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 12,
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFFB3AFA8),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _formatDuration(widget.totalMinutes),
                      style: const TextStyle(
                        fontSize: 38,
                        height: 1.05,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFF2EFE9),
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'of ${_formatGoalHours(widget.weeklyGoalMinutes)} weekly goal · $_goalPercent%',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF8E8C88),
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 14),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: SizedBox(
                        height: 5,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            const ColoredBox(color: Color(0xFF232327)),
                            FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: progress,
                              child: const ColoredBox(color: Color(0xFFF2EFE9)),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: Color(0xFF232327),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _CardMetric(
                            label: 'STREAK',
                            value: '${widget.streakDays}d',
                          ),
                        ),
                        Expanded(
                          child: _CardMetric(
                            label: 'TASKS',
                            value: '${widget.completedTasks}',
                          ),
                        ),
                        Expanded(
                          child: _CardMetric(
                            label: 'GOAL',
                            value: '$_goalPercent%',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _copySummary,
                    icon: const Icon(Icons.copy_rounded, size: 17),
                    label: const Text('Copy Summary'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: bone,
                      backgroundColor: surface,
                      side: BorderSide(color: divider),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _exporting ? null : _downloadCard,
                    icon: _exporting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_rounded, size: 17),
                    label: Text(_exporting ? 'Exporting…' : 'Download Card'),
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          isDark ? const Color(0xFFF2EFE9) : const Color(0xFF171614),
                      foregroundColor:
                          isDark ? const Color(0xFF0E0E10) : const Color(0xFFF2EFE9),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CardMetric extends StatelessWidget {
  const _CardMetric({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            letterSpacing: 1.4,
            fontWeight: FontWeight.w500,
            color: Color(0xFF8E8C88),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: Color(0xFFF2EFE9),
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
