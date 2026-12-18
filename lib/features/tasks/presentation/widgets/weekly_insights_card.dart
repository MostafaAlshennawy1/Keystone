import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/liquid_glass.dart';
import '../../domain/entities/task_entity.dart';

/// Displays a 7-day completion bar chart and active completion streak.
class WeeklyInsightsCard extends StatefulWidget {
  const WeeklyInsightsCard({super.key, required this.allTasks});
  final List<TaskEntity> allTasks;

  @override
  State<WeeklyInsightsCard> createState() => _WeeklyInsightsCardState();
}

class _WeeklyInsightsCardState extends State<WeeklyInsightsCard> {
  static final DateFormat _weekdayFormat = DateFormat.E();

  late List<DateTime> _days;
  late List<int> _values;
  late int _weeklyTotal;
  late int _maxCount;
  late int _streak;
  late DateTime _today;

  @override
  void initState() {
    super.initState();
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

    return GlassContainer(
      enableBlur: false,
      borderRadius: 22,
      blurSigma: 14,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Weekly Pulse',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              GlassPill(
                isSelected: _streak > 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.local_fire_department_rounded,
                      size: 14,
                      color: _streak > 0
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '$_streak d streak',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: _streak > 0 ? scheme.primary : scheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              GlassPill(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle_outline_rounded,
                      size: 14,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '$_weeklyTotal done',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 76,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(_days.length, (i) {
                final count = _values[i];
                final fraction = count == 0
                    ? 0.1
                    : (count / _maxCount).clamp(0.18, 1.0);
                final isToday = i == _days.length - 1;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: FractionallySizedBox(
                              heightFactor: fraction,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 300),
                                width: 16,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  gradient: count > 0
                                      ? LinearGradient(
                                          begin: Alignment.bottomCenter,
                                          end: Alignment.topCenter,
                                          colors: [
                                            scheme.primary,
                                            const Color(0xFF38BDF8),
                                          ],
                                        )
                                      : null,
                                  color: count == 0
                                      ? scheme.onSurface.withValues(alpha: 0.1)
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _WeeklyInsightsCardState._weekdayFormat.format(_days[i]).substring(0, 1),
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: isToday
                                ? FontWeight.w800
                                : FontWeight.w500,
                            color: isToday
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}
