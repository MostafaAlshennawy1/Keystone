import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../progress/presentation/widgets/weekly_focus_card_sheet.dart';
import '../../domain/entities/task_entity.dart';

/// Displays a flat, collapsible weekly review card matching the Keystone
/// preview (`REVIEW · WEEK XX`, real focus summary, dashed top line, 7 slim
/// pill bars, and `#F2EFE9` ember dots for zero-activity days).
class WeeklyInsightsCard extends StatefulWidget {
  const WeeklyInsightsCard({
    super.key,
    required this.allTasks,
    this.initiallyExpanded = true,
    this.dailyFocusMinutes = const <String, int>{},
    this.weeklyGoalHours = 35,
    this.weekStartDay = DateTime.monday,
    this.streakDays = 0,
    this.activeThemeName,
  });

  final List<TaskEntity> allTasks;
  final bool initiallyExpanded;
  final Map<String, int> dailyFocusMinutes;
  final int weeklyGoalHours;
  final int weekStartDay;
  final int streakDays;
  final String? activeThemeName;

  @override
  State<WeeklyInsightsCard> createState() => _WeeklyInsightsCardState();
}

class _WeeklyInsightsCardState extends State<WeeklyInsightsCard> {
  static final DateFormat _weekdayFormat = DateFormat.E();
  static final DateFormat _dayLabelFormat = DateFormat('EEE d MMM');

  late bool _expanded;
  late List<DateTime> _days;
  late List<int> _focusValues;
  late List<int> _taskValues;
  late List<int> _values;
  late bool _usingFocusMinutes;
  late int _totalMinutes;
  late int _totalTasks;
  late int _activeDays;
  late int _maxCount;
  late int _weekNumber;
  late DateTime _today;
  int? _zeroDayIndex;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
    _computeInsights();
  }

  @override
  void didUpdateWidget(WeeklyInsightsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.allTasks != widget.allTasks ||
        oldWidget.dailyFocusMinutes != widget.dailyFocusMinutes ||
        oldWidget.weeklyGoalHours != widget.weeklyGoalHours ||
        oldWidget.weekStartDay != widget.weekStartDay) {
      _computeInsights();
    }
  }

  DateTime _dayKey(DateTime dt) {
    final local = dt.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  String _formatDayKey(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  int _isoWeekNumber(DateTime date) {
    final thursday = date.add(Duration(days: 4 - date.weekday));
    final firstJan = DateTime(thursday.year, 1, 1);
    return ((thursday.difference(firstJan).inDays) ~/ 7) + 1;
  }

  void _computeInsights() {
    _today = _dayKey(DateTime.now());
    _weekNumber = _isoWeekNumber(_today);

    final diff = (_today.weekday - widget.weekStartDay + 7) % 7;
    final startOfWeek = _today.subtract(Duration(days: diff));
    _days = List.generate(7, (i) => startOfWeek.add(Duration(days: i)));

    final countsByDay = <DateTime, int>{};
    for (final task in widget.allTasks) {
      if (!task.isCompleted) continue;
      final ts = task.completedAt ?? task.updatedAt;
      final key = _dayKey(ts);
      countsByDay[key] = (countsByDay[key] ?? 0) + 1;
    }

    _focusValues = _days.map((d) {
      final raw = widget.dailyFocusMinutes[_formatDayKey(d)] ?? 0;
      return raw < 0 ? 0 : raw;
    }).toList();
    _taskValues = _days.map((d) => countsByDay[d] ?? 0).toList();

    _totalMinutes = _focusValues.fold<int>(0, (a, b) => a + b);
    _totalTasks = _taskValues.fold<int>(0, (a, b) => a + b);

    _usingFocusMinutes = _focusValues.any((v) => v > 0);
    _values = _usingFocusMinutes ? _focusValues : _taskValues;
    _activeDays = _values.where((v) => v > 0).length;
    _maxCount = _values.fold<int>(1, (a, b) => b > a ? b : a);

    _zeroDayIndex = null;
    for (var i = _values.length - 1; i >= 0; i--) {
      if (_values[i] == 0) {
        _zeroDayIndex = i;
        break;
      }
    }
  }

  String _formatDuration(int minutes) {
    final h = minutes ~/ 60;
    final m = (minutes % 60).toString().padLeft(2, '0');
    return '${h}h ${m}m';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final surfaceColor =
        isDark ? const Color(0xFF141416) : const Color(0xFFECE8E0);
    final dividerColor =
        isDark ? const Color(0xFF202024) : const Color(0xFFDAD4C9);
    final dashedColor =
        isDark ? const Color(0xFF343438) : const Color(0xFFC5BEB2);
    final mutedColor =
        isDark ? const Color(0xFF8E8C88) : const Color(0xFF6B6760);
    final dimColor =
        isDark ? const Color(0xFF5E5D59) : const Color(0xFF8E8A82);
    final boneColor =
        isDark ? const Color(0xFFF2EFE9) : const Color(0xFF171614);
    final barColor =
        isDark ? const Color(0xFFC9C5BD) : const Color(0xFF5E5A53);
    final barPeakColor =
        isDark ? const Color(0xFFE8E4DC) : const Color(0xFF171614);
    const emberColor = Color(0xFFF2EFE9);

    final goalHours = widget.weeklyGoalHours;
    final goalMinutes = goalHours > 0 ? goalHours * 60 : 0;
    final pct =
        goalMinutes > 0 ? ((_totalMinutes * 100) / goalMinutes).round() : 0;
    final formattedTotal = _formatDuration(_totalMinutes);
    final summaryText = '$formattedTotal of ${goalHours}h · $pct%';

    final footerDay = _zeroDayIndex != null ? _days[_zeroDayIndex!] : _today;
    final String footerText;
    final String footerMetric;
    final Color footerMetricColor;

    if (_activeDays == 0) {
      footerText = 'No completed blocks recorded this week yet.';
      footerMetric = '0m';
      footerMetricColor = emberColor;
    } else if (_usingFocusMinutes) {
      final dayLabel = _activeDays == 1 ? 'day' : 'days';
      if (_totalTasks > 0) {
        final taskLabel = _totalTasks == 1 ? 'task' : 'tasks';
        footerText =
            '$_totalTasks completed $taskLabel across $_activeDays active $dayLabel.';
      } else {
        footerText = '$_activeDays active $dayLabel recorded this week.';
      }
      footerMetric = _totalMinutes < 60 ? '${_totalMinutes}m' : formattedTotal;
      footerMetricColor = boneColor;
    } else {
      final dayLabel = _activeDays == 1 ? 'day' : 'days';
      final taskLabel = _totalTasks == 1 ? 'task' : 'tasks';
      footerText =
          '$_totalTasks completed $taskLabel across $_activeDays active $dayLabel.';
      footerMetric = '$_totalTasks done';
      footerMetricColor = boneColor;
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: ColoredBox(
        color: surfaceColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'REVIEW · WEEK $_weekNumber',
                            style: TextStyle(
                              fontSize: 12,
                              letterSpacing: 1.68,
                              fontWeight: FontWeight.w500,
                              color: mutedColor,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            summaryText,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: boneColor,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        WeeklyFocusCardSheet.show(
                          context,
                          weekLabel: 'Week $_weekNumber',
                          totalMinutes: _totalMinutes,
                          weeklyGoalMinutes: goalMinutes,
                          streakDays: widget.streakDays,
                          completedTasks: _totalTasks,
                          activeThemeName: widget.activeThemeName,
                        );
                      },
                      icon: Icon(
                        Icons.ios_share_rounded,
                        size: 14,
                        color: mutedColor,
                      ),
                      label: Text(
                        'Share Card',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: mutedColor,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        minimumSize: const Size(0, 30),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _expanded ? 'CLOSE' : 'OPEN',
                      style: TextStyle(
                        fontSize: 12,
                        letterSpacing: 1.68,
                        fontWeight: FontWeight.w500,
                        color: mutedColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_expanded) ...[
              Divider(height: 1, thickness: 1, color: dividerColor),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Stack(
                      children: [
                        Positioned(
                          top: 12,
                          left: 0,
                          right: 0,
                          child: CustomPaint(
                            size: const Size(double.infinity, 1),
                            painter: _DashedLinePainter(color: dashedColor),
                          ),
                        ),
                        SizedBox(
                          height: 86,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: List.generate(_days.length, (i) {
                              final count = _values[i];
                              final isPeak = count > 0 && count == _maxCount;
                              final barHeight = count == 0
                                  ? 6.0
                                  : (18.0 + (count / _maxCount) * 44.0)
                                      .clamp(18.0, 62.0);
                              return Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Container(
                                      width: 8,
                                      height: barHeight,
                                      decoration: BoxDecoration(
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        color: count == 0
                                            ? emberColor
                                            : (isPeak
                                                ? barPeakColor
                                                : barColor),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      _weekdayFormat
                                          .format(_days[i])
                                          .substring(0, 1),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: dimColor,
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
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _dayLabelFormat.format(footerDay),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: boneColor,
                          ),
                        ),
                        Text(
                          footerMetric,
                          style: TextStyle(
                            fontSize: 12,
                            fontFamily: 'monospace',
                            color: footerMetricColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      footerText,
                      style: TextStyle(
                        fontSize: 12,
                        color: mutedColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  const _DashedLinePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    const dashWidth = 4.0;
    const dashSpace = 4.0;
    var x = 0.0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, 0), Offset(x + dashWidth, 0), paint);
      x += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter oldDelegate) =>
      oldDelegate.color != color;
}
