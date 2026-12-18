import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/liquid_glass.dart';
import '../../domain/entities/task_entity.dart';
import 'task_card.dart';

/// 14-day agenda strip with scheduled day selection and unscheduled filter.
///
/// Builds as slivers ([SliverMainAxisGroup]) so it can be embedded in a
/// `CustomScrollView`: the day strip/label are a box, and the day's tasks are
/// a lazy `SliverList` instead of eagerly-built card widgets.
class CalendarAgendaView extends StatefulWidget {
  const CalendarAgendaView({
    super.key,
    required this.tasks,
    required this.onToggleComplete,
    required this.onTapTask,
    required this.onDeleteTask,
  });

  final List<TaskEntity> tasks;
  final void Function(TaskEntity task) onToggleComplete;
  final void Function(TaskEntity task) onTapTask;
  final void Function(TaskEntity task) onDeleteTask;

  @override
  State<CalendarAgendaView> createState() => _CalendarAgendaViewState();
}

class _CalendarAgendaViewState extends State<CalendarAgendaView> {
  static final DateFormat _weekdayFormat = DateFormat.E();
  static final DateFormat _labelFormat = DateFormat.MMMEd();

  late DateTime _selectedDay;
  bool _showUnscheduled = false;

  late List<DateTime> _stripDays;
  late Map<DateTime, int> _countsByDay;
  late List<TaskEntity> _dayTasks;
  late List<TaskEntity> _unscheduled;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDay = DateTime(now.year, now.month, now.day);
    _computeTasks();
  }

  @override
  void didUpdateWidget(CalendarAgendaView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tasks != widget.tasks) {
      _computeTasks();
    }
  }

  void _computeTasks() {
    final now = DateTime.now();
    final baseDay = DateTime(now.year, now.month, now.day);
    _stripDays = List.generate(14, (i) => baseDay.add(Duration(days: i)));

    _countsByDay = <DateTime, int>{};
    _dayTasks = <TaskEntity>[];
    _unscheduled = <TaskEntity>[];
    
    for (final task in widget.tasks) {
      final due = task.dueDate;
      if (due == null) {
        _unscheduled.add(task);
        continue;
      }
      final day = _dayKey(due);
      _countsByDay[day] = (_countsByDay[day] ?? 0) + 1;
      if (day == _selectedDay) _dayTasks.add(task);
    }
  }

  static DateTime _dayKey(DateTime dt) {
    final local = dt.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    
    final displayed = _showUnscheduled ? _unscheduled : _dayTasks;

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 76,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _stripDays.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final day = _stripDays[index];
                    final selected =
                        !_showUnscheduled && _dayKey(day) == _selectedDay;
                    final hasDue = (_countsByDay[_dayKey(day)] ?? 0) > 0;

                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          _showUnscheduled = false;
                          _selectedDay = _dayKey(day);
                        });
                        _computeTasks();
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 54,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          color: selected
                              ? scheme.primary.withValues(alpha: 0.22)
                              : scheme.surface.withValues(alpha: 0.35),
                          border: Border.all(
                            color: selected
                                ? scheme.primary
                                : scheme.onSurface.withValues(alpha: 0.12),
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              _weekdayFormat.format(day).substring(0, 3),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: selected
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${day.day}',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: selected
                                    ? scheme.primary
                                    : scheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: hasDue
                                    ? scheme.primary
                                    : Colors.transparent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _showUnscheduled
                          ? 'Unscheduled (${_unscheduled.length})'
                          : '${_labelFormat.format(_selectedDay)} (${_dayTasks.length})',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  GlassPill(
                    isSelected: _showUnscheduled,
                    onTap: () =>
                        setState(() => _showUnscheduled = !_showUnscheduled),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Text(
                      'Unscheduled (${_unscheduled.length})',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: _showUnscheduled
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: _showUnscheduled
                            ? scheme.primary
                            : scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
        if (displayed.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  _showUnscheduled
                      ? 'All tasks have due dates'
                      : 'No tasks scheduled for this day',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          )
        else
          SliverList.builder(
            itemCount: displayed.length,
            itemBuilder: (context, index) {
              final task = displayed[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: RepaintBoundary(
                  child: TaskCard(
                    task: task,
                    onToggleComplete: () => widget.onToggleComplete(task),
                    onTap: () => widget.onTapTask(task),
                    onDelete: () => widget.onDeleteTask(task),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
