import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/liquid_glass.dart';
import '../../domain/entities/task_entity.dart';

/// Displays a flat, minimal 7-day completion review card matching the Keystone
/// Carbon / Bone / Ember design (no gradients, slim vertical bars, dashed goal
/// hairline, ember dot for zero-activity days).
class WeeklyInsightsCard extends StatefulWidget {
  const WeeklyInsightsCard({
    super.key,
    required this.allTasks,
    this.initiallyExpanded = true,
  });
  final List<TaskEntity> allTasks;
  final bool initiallyExpanded;

  @override
  State<WeeklyInsightsCard> createState() => _WeeklyInsightsCardState();
}

class _WeeklyInsightsCardState extends State<WeeklyInsightsCard> {
  static final DateFormat _weekdayFormat = DateFormat.E();

  late bool _expanded;
  late List<DateTime> _days;
  late List<int> _values;
  late int _weeklyTotal;
  late int _maxCount;
  late int _streak;
  late DateTime _today;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
    _computeInsights();
  }

  @override
  void didUpdateWidget(WeeklyInsightsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.allTasks != widget.allTasks) {
      _computeInsights();
    }
  }

  DateTime _dayKey(DateTime dt) {
    final local = dt.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  void _computeInsights() {
    _today = _dayKey(DateTime.now());

    final countsByDay = <DateTime, int>{};
    for (final task in widget.allTasks) {
      if (!task.isCompleted) continue;
      final ts = task.completedAt ?? task.updatedAt;
      final key = _dayKey(ts);
      countsByDay[key] = (countsByDay[key] ?? 0) + 1;
    }

    _days = List.generate(7, (i) => _today.subtract(Duration(days: 6 - i)));
    _values = _days.map((d) => countsByDay[d] ?? 0).toList();
    _weeklyTotal = _values.fold<int>(0, (a, b) => a + b);
    _maxCount = _values.fold<int>(1, (a, b) => b > a ? b : a);

    _streak = 0;
    var cursor = _today;
    while ((countsByDay[cursor] ?? 0) > 0) {
      _streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final barColor = isDark
        ? const Color(0xFFC9C5BD)
        : const Color(0xFF4A4742);
    final barPeakColor = isDark
        ? const Color(0xFFF2EFE9)
        : const Color(0xFF171614);
    final emptyDotColor = const Color(0xFFE05A2B);
    final dividerColor = isDark
        ? const Color(0xFF2E2E33)
        : const Color(0xFFD6D0C6);

    return GlassContainer(
      borderRadius: 18,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'WEEKLY REVIEW',
                          style: theme.textTheme.labelSmall?.copyWith(
                            letterSpacing: 1.4,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$_streak d streak  ·  $_weeklyTotal done',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    _expanded ? 'CLOSE' : 'OPEN',
                    style: theme.textTheme.labelSmall?.copyWith(
                      letterSpacing: 1.3,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            Divider(height: 1, thickness: 1, color: dividerColor),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Divider(
                      height: 1,
                      thickness: 1,
                      color: dividerColor,
                    ),
                  ),
                  SizedBox(
                    height: 76,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: List.generate(_days.length, (i) {
                        final count = _values[i];
                        final isToday = i == _days.length - 1;
                        final barHeight = count == 0
                            ? 6.0
                            : (14.0 + (count / _maxCount) * 40.0)
                                .clamp(14.0, 54.0);
                        final isPeak = count > 0 && count == _maxCount;

                        return Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Container(
                                width: 8,
                                height: barHeight,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  color: count == 0
                                      ? emptyDotColor
                                      : (isPeak || isToday
                                          ? barPeakColor
                                          : barColor),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _WeeklyInsightsCardState._weekdayFormat
                                    .format(_days[i])
                                    .substring(0, 1),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: isToday
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: isToday
                                      ? scheme.onSurface
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
