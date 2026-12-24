import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/progress_rules.dart';

/// Flat Carbon/Bone/Ember modal bottom sheet displaying the user's current
/// streak, best streak, total freezes used, and the last 14 days of activity.
class StreakHistorySheet extends StatelessWidget {
  const StreakHistorySheet({super.key, required this.summary});

  final ProgressSummary summary;

  static Future<void> show(
    BuildContext context, {
    required ProgressSummary summary,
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
      builder: (_) => StreakHistorySheet(summary: summary),
    );
  }

  static final DateFormat _dayLabelFormat = DateFormat('EEE d MMM');

  DateTime _parseDay(String day) {
    final parts = day.split('-');
    if (parts.length != 3) return DateTime.now();
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final surfaceColor =
        isDark ? const Color(0xFF141416) : const Color(0xFFECE8E0);
    final dividerColor =
        isDark ? const Color(0xFF202024) : const Color(0xFFDAD4C9);
    final boneColor =
        isDark ? const Color(0xFFF2EFE9) : const Color(0xFF171614);
    final mutedColor =
        isDark ? const Color(0xFF8E8C88) : const Color(0xFF6B6760);
    final dimColor =
        isDark ? const Color(0xFF5E5D59) : const Color(0xFF8E8A82);
    const emberColor = Color(0xFFE05A2B);
    final freezeColor =
        isDark ? const Color(0xFFD99B26) : const Color(0xFFA67210);

    var bestStreak = 0;
    var currentRun = 0;
    var totalFreezes = 0;
    var inRun = false;

    final entries = <_StreakDayEntry>[];
    for (final record in summary.days) {
      final broke = !record.isWorkDay && !record.froze && inRun;
      if (record.isWorkDay) {
        currentRun++;
        inRun = true;
        if (currentRun > bestStreak) {
          bestStreak = currentRun;
        }
      } else if (record.froze) {
        totalFreezes++;
        // Freeze preserves `currentRun` and `inRun` without incrementing.
      } else {
        currentRun = 0;
        inRun = false;
      }
      entries.add(_StreakDayEntry(record: record, broke: broke));
    }

    final windowStart = entries.length > 14 ? entries.length - 14 : 0;
    final recentEntries = entries.sublist(windowStart);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.82,
        ),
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
                    color: dividerColor,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'STREAK HISTORY',
                          style: TextStyle(
                            fontSize: 12,
                            letterSpacing: 1.68,
                            fontWeight: FontWeight.w500,
                            color: mutedColor,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Last 14 days breakdown',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: boneColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close, size: 20, color: mutedColor),
                    tooltip: 'Close',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _StatTile(
                      label: 'CURRENT',
                      value: '${summary.currentStreak}',
                      valueColor: boneColor,
                      labelColor: mutedColor,
                      surfaceColor: surfaceColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _StatTile(
                      label: 'BEST',
                      value: '$bestStreak',
                      valueColor: boneColor,
                      labelColor: mutedColor,
                      surfaceColor: surfaceColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _StatTile(
                      label: 'FREEZES',
                      value: '$totalFreezes',
                      valueColor: freezeColor,
                      labelColor: mutedColor,
                      surfaceColor: surfaceColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (recentEntries.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 24,
                  ),
                  decoration: BoxDecoration(
                    color: surfaceColor,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'No activity recorded yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: mutedColor),
                  ),
                )
              else
                Flexible(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: ColoredBox(
                      color: surfaceColor,
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: recentEntries.length,
                        separatorBuilder: (_, _) => Divider(
                          height: 1,
                          thickness: 1,
                          color: dividerColor,
                        ),
                        itemBuilder: (context, index) {
                          final entry = recentEntries[index];
                          final record = entry.record;
                          final label =
                              _dayLabelFormat.format(_parseDay(record.day));

                          return _StreakDayRow(
                            label: label,
                            record: record,
                            broke: entry.broke,
                            boneColor: boneColor,
                            mutedColor: mutedColor,
                            dimColor: dimColor,
                            emberColor: emberColor,
                            freezeColor: freezeColor,
                          );
                        },
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StreakDayEntry {
  const _StreakDayEntry({required this.record, required this.broke});

  final DailyStatsRecord record;
  final bool broke;
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.valueColor,
    required this.labelColor,
    required this.surfaceColor,
  });

  final String label;
  final String value;
  final Color valueColor;
  final Color labelColor;
  final Color surfaceColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              letterSpacing: 1.4,
              fontWeight: FontWeight.w500,
              color: labelColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: valueColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _StreakDayRow extends StatelessWidget {
  const _StreakDayRow({
    required this.label,
    required this.record,
    required this.broke,
    required this.boneColor,
    required this.mutedColor,
    required this.dimColor,
    required this.emberColor,
    required this.freezeColor,
  });

  final String label;
  final DailyStatsRecord record;
  final bool broke;
  final Color boneColor;
  final Color mutedColor;
  final Color dimColor;
  final Color emberColor;
  final Color freezeColor;

  @override
  Widget build(BuildContext context) {
    final Color dotColor;
    if (record.isWorkDay) {
      dotColor = boneColor;
    } else if (record.froze) {
      dotColor = freezeColor;
    } else if (broke) {
      dotColor = emberColor;
    } else {
      dotColor = dimColor;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: dotColor,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: record.isWorkDay ? boneColor : mutedColor,
                  ),
                ),
                const SizedBox(height: 2),
                if (record.isWorkDay)
                  Text(
                    _activeSubtitle(record),
                    style: TextStyle(
                      fontSize: 11,
                      color: mutedColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  )
                else if (record.froze)
                  Container(
                    margin: const EdgeInsets.only(top: 2),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: freezeColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Freeze used · streak saved',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: freezeColor,
                      ),
                    ),
                  )
                else if (broke)
                  Container(
                    margin: const EdgeInsets.only(top: 2),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: emberColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Streak broke',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: emberColor,
                      ),
                    ),
                  )
                else
                  Text(
                    'No activity',
                    style: TextStyle(fontSize: 11, color: dimColor),
                  ),
              ],
            ),
          ),
          if (record.isWorkDay)
            Text(
              '+${record.points} pts',
              style: TextStyle(
                fontSize: 12,
                fontFamily: 'monospace',
                fontWeight: FontWeight.w600,
                color: boneColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    );
  }

  String _activeSubtitle(DailyStatsRecord record) {
    final parts = <String>[
      '${record.focusMinutes}m',
      '${record.tasksDone} ${record.tasksDone == 1 ? 'task' : 'tasks'} done',
    ];
    if (record.solves > 0) {
      parts.add('${record.solves} ${record.solves == 1 ? 'solve' : 'solves'}');
    }
    return parts.join(' · ');
  }
}
