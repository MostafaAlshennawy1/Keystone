import 'package:flutter/material.dart';

import '../../domain/progress_rules.dart';

/// Monochrome Obsidian / Warm-Bone GitHub-style 365-day activity heatmap
/// reading strictly from [DailyStatsRecord] rows.
class AnnualActivityHeatmap extends StatefulWidget {
  const AnnualActivityHeatmap({
    super.key,
    required this.days,
    required this.today,
    this.weeks = 52,
  });

  final List<DailyStatsRecord> days;
  final DateTime today;
  final int weeks;

  @override
  State<AnnualActivityHeatmap> createState() => _AnnualActivityHeatmapState();
}

class _AnnualActivityHeatmapState extends State<AnnualActivityHeatmap> {
  DailyStatsRecord? _selected;

  static String _dayKey(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-'
      '${dt.month.toString().padLeft(2, '0')}-'
      '${dt.day.toString().padLeft(2, '0')}';

  int _bucketFor(DailyStatsRecord? record) {
    if (record == null) return 0;
    final mins = record.focusMinutes;
    if (mins >= 120) return 4;
    if (mins >= 60) return 3;
    if (mins >= 30) return 2;
    if (mins > 0 || record.points > 0) return 1;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final byDay = {for (final r in widget.days) r.day: r};

    final todayLocal = DateTime(
      widget.today.year,
      widget.today.month,
      widget.today.day,
    );
    final totalDays = widget.weeks * 7;
    final startDay = todayLocal.subtract(Duration(days: totalDays - 1));

    final palette = isDark
        ? const [
            Color(0xFF1A1A1E),
            Color(0xFF3A3936),
            Color(0xFF6B6861),
            Color(0xFFB5B0A8),
            Color(0xFFF2EFE9),
          ]
        : const [
            Color(0xFFECE8E0),
            Color(0xFFC9C4B9),
            Color(0xFF8E887E),
            Color(0xFF4F4C46),
            Color(0xFF171614),
          ];
    final freezeColor = isDark
        ? const Color(0xFF6EE7B7)
        : const Color(0xFF15803D);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'YEARLY CONSISTENCY',
                style: TextStyle(
                  color: cs.onSurfaceVariant,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                ),
              ),
              const Spacer(),
              Text(
                'Less',
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 10),
              ),
              const SizedBox(width: 4),
              for (final c in palette) ...[
                Container(
                  width: 9,
                  height: 9,
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  decoration: BoxDecoration(
                    color: c,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
              const SizedBox(width: 4),
              Text(
                'More',
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 10),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var w = 0; w < widget.weeks; w++)
                  Padding(
                    padding: const EdgeInsets.only(right: 3),
                    child: Column(
                      children: [
                        for (var d = 0; d < 7; d++) ...[
                          Builder(
                            builder: (_) {
                              final date = startDay.add(
                                Duration(days: w * 7 + d),
                              );
                              final key = _dayKey(date);
                              final rec = byDay[key];
                              final bucket = _bucketFor(rec);
                              final froze = rec?.froze ?? false;
                              final isSelected = _selected?.day == key;
                              return GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  setState(() {
                                    _selected =
                                        rec ??
                                        DailyStatsRecord(
                                          day: key,
                                          focusMinutes: 0,
                                          solves: 0,
                                          tasksDone: 0,
                                          points: 0,
                                          rating: 0,
                                          isWorkDay: false,
                                          froze: false,
                                        );
                                  });
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(1.5),
                                  child: Container(
                                    width: 11,
                                    height: 11,
                                    decoration: BoxDecoration(
                                      color: palette[bucket],
                                      borderRadius: BorderRadius.circular(2.5),
                                      border: isSelected
                                          ? Border.all(
                                              color: cs.primary,
                                              width: 1.5,
                                            )
                                          : froze
                                          ? Border.all(
                                              color: freezeColor,
                                              width: 1.3,
                                            )
                                          : null,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (_selected != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: theme.dividerColor),
              ),
              child: Text(
                '${_selected!.day} · ${_selected!.focusMinutes}m focus · '
                '${_selected!.tasksDone} tasks · ${_selected!.points} pts'
                '${_selected!.froze ? ' · Freeze used' : ''}',
                style: TextStyle(
                  color: cs.onSurface,
                  fontSize: 12,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
