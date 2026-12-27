import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/entities/task_entity.dart';
import '../../domain/task_due_time.dart';
import '../../domain/task_schedule_helper.dart';

/// Flat Carbon / Bone / Ember day timeline showing timed tasks along a hairline
/// clock gutter, conflict detection with one-tap `+30m` resolution, and an
/// `UNTIMED` section below.
class DayTimelineView extends StatelessWidget {
  const DayTimelineView({
    super.key,
    required this.tasks,
    required this.selectedDay,
    required this.onTapTask,
    required this.onToggleTask,
    required this.onQuickReschedule,
    this.onFixConflict,
    this.onDropTaskAtHour,
    this.manualOrderIds = const [],
  });

  final List<TaskEntity> tasks;
  final DateTime selectedDay;
  final ValueChanged<TaskEntity> onTapTask;
  final ValueChanged<TaskEntity> onToggleTask;
  final ValueChanged<TaskEntity> onQuickReschedule;
  final void Function(TaskEntity task, DateTime newDue)? onFixConflict;
  final void Function(TaskEntity task, DateTime targetDateTime)?
      onDropTaskAtHour;
  final List<String> manualOrderIds;

  static final DateFormat _clockFormat = DateFormat('HH:mm');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final dayTasks = tasksForDayOrdered(
      tasks,
      selectedDay,
      manualOrderIds: manualOrderIds,
    );

    if (dayTasks.isEmpty) {
      return _EmptyDayState(
        scheme: scheme,
        isDark: isDark,
      );
    }

    final conflicts = findTimeConflicts(dayTasks);
    final conflictingTaskIds = <String>{
      for (final group in conflicts.values)
        for (final t in group) t.id,
    };
    final occupiedMinuteKeys = <String>{
      for (final t in dayTasks)
        if (!t.isDeleted && !t.isCompleted && hasExplicitTime(t.dueDate))
          minuteKeyFor(t.dueDate!),
    };

    final timedTasks = <TaskEntity>[];
    final untimedTasks = <TaskEntity>[];
    for (final task in dayTasks) {
      if (hasExplicitTime(task.dueDate) &&
          isSameLocalDay(task.dueDate!, selectedDay)) {
        timedTasks.add(task);
      } else {
        untimedTasks.add(task);
      }
    }

    final nextTaskId = timedTasks
        .where((t) => !t.isCompleted)
        .map((t) => t.id)
        .firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (conflicts.isNotEmpty) ...[
          _ConflictBanner(
            conflicts: conflicts,
            occupiedMinuteKeys: occupiedMinuteKeys,
            onFixConflict: onFixConflict,
          ),
          const SizedBox(height: 12),
        ],
        if (timedTasks.isNotEmpty)
          for (var i = 0; i < timedTasks.length; i++)
            _HourSlotDragTarget(
              targetDateTime: DateTime(
                selectedDay.year,
                selectedDay.month,
                selectedDay.day,
                timedTasks[i].dueDate!.toLocal().hour,
              ),
              hasExistingTaskAtSlot: timedTasks.any(
                (t) =>
                    !t.isDeleted &&
                    !t.isCompleted &&
                    t.dueDate != null &&
                    t.dueDate!.toLocal().hour ==
                        timedTasks[i].dueDate!.toLocal().hour,
              ),
              onDropTask: (droppedTask, target) {
                final hasConflict = timedTasks.any(
                  (t) =>
                      t.id != droppedTask.id &&
                      !t.isDeleted &&
                      !t.isCompleted &&
                      t.dueDate != null &&
                      t.dueDate!.toLocal().hour == target.hour,
                );
                if (onDropTaskAtHour != null) {
                  onDropTaskAtHour!(droppedTask, target);
                } else if (onFixConflict != null) {
                  onFixConflict!(droppedTask, target);
                } else {
                  onQuickReschedule(droppedTask);
                }
                if (hasConflict) {
                  final label = _clockFormat.format(target);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Time conflict at $label — consider nudging +30m.',
                      ),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              },
              child: _TimelineRow(
                task: timedTasks[i],
                timeLabel:
                    _clockFormat.format(timedTasks[i].dueDate!.toLocal()),
                isFirst: i == 0,
                isLast: i == timedTasks.length - 1,
                isConflict: conflictingTaskIds.contains(timedTasks[i].id),
                isNext: timedTasks[i].id == nextTaskId,
                onTap: () => onTapTask(timedTasks[i]),
                onToggle: () => onToggleTask(timedTasks[i]),
                onQuickReschedule: () => onQuickReschedule(timedTasks[i]),
              ),
            ),
        if (untimedTasks.isNotEmpty) ...[
          if (timedTasks.isNotEmpty) const SizedBox(height: 16),
          _SectionHeader(
            label: 'UNTIMED',
            count: untimedTasks.length,
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < untimedTasks.length; i++) ...[
            _TaskFlatTile(
              task: untimedTasks[i],
              isConflict: false,
              onTap: () => onTapTask(untimedTasks[i]),
              onToggle: () => onToggleTask(untimedTasks[i]),
              onQuickReschedule: () => onQuickReschedule(untimedTasks[i]),
            ),
            if (i != untimedTasks.length - 1) const SizedBox(height: 8),
          ],
        ],
      ],
    );
  }
}

class _HourSlotDragTarget extends StatelessWidget {
  const _HourSlotDragTarget({
    required this.targetDateTime,
    required this.hasExistingTaskAtSlot,
    required this.onDropTask,
    required this.child,
  });

  final DateTime targetDateTime;
  final bool hasExistingTaskAtSlot;
  final void Function(TaskEntity task, DateTime targetDateTime) onDropTask;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return DragTarget<TaskEntity>(
      onWillAcceptWithDetails: (details) => true,
      onAcceptWithDetails: (details) {
        onDropTask(details.data, targetDateTime);
      },
      builder: (context, candidateData, rejectedData) {
        final isHovered = candidateData.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: isHovered
                ? Border.all(
                    color: hasExistingTaskAtSlot
                        ? scheme.error
                        : scheme.primary,
                    width: 1.5,
                  )
                : null,
            color: isHovered
                ? (hasExistingTaskAtSlot ? scheme.error : scheme.primary)
                    .withValues(alpha: isDark ? 0.12 : 0.08)
                : Colors.transparent,
          ),
          child: child,
        );
      },
    );
  }
}

class _ConflictBanner extends StatelessWidget {
  const _ConflictBanner({
    required this.conflicts,
    required this.occupiedMinuteKeys,
    required this.onFixConflict,
  });

  final Map<String, List<TaskEntity>> conflicts;
  final Set<String> occupiedMinuteKeys;
  final void Function(TaskEntity task, DateTime newDue)? onFixConflict;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final sortedKeys = conflicts.keys.toList()..sort();
    final firstKey = sortedKeys.first;
    final firstGroup = conflicts[firstKey]!;
    final timePart = firstKey.split(' ').last;
    final taskToMove = firstGroup.length > 1 ? firstGroup[1] : firstGroup[0];
    final extraCount = conflicts.length - 1;

    final headline = extraCount > 0
        ? '${firstGroup.length} tasks overlap at $timePart (+$extraCount more)'
        : '${firstGroup.length} tasks overlap at $timePart';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.primary.withValues(alpha: isDark ? 0.55 : 0.45),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.warning_amber_rounded,
            size: 18,
            color: scheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Time conflict',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                ),
                Text(
                  headline,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: onFixConflict == null
                ? null
                : () {
                    final newDue = suggestConflictFix(
                      taskToMove,
                      occupiedMinuteKeys,
                    );
                    onFixConflict!(taskToMove, newDue);
                  },
            style: TextButton.styleFrom(
              backgroundColor: scheme.primary,
              foregroundColor: scheme.onPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: const Size(0, 34),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              textStyle: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            child: const Text('Fix (+30m)'),
          ),
        ],
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.task,
    required this.timeLabel,
    required this.isFirst,
    required this.isLast,
    required this.isConflict,
    required this.isNext,
    required this.onTap,
    required this.onToggle,
    required this.onQuickReschedule,
  });

  final TaskEntity task;
  final String timeLabel;
  final bool isFirst;
  final bool isLast;
  final bool isConflict;
  final bool isNext;
  final VoidCallback onTap;
  final VoidCallback onToggle;
  final VoidCallback onQuickReschedule;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hairline = theme.dividerColor;
    final dotColor = (isConflict || isNext)
        ? scheme.primary
        : (task.isCompleted
            ? scheme.onSurfaceVariant.withValues(alpha: 0.45)
            : scheme.outlineVariant);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 52,
            child: Padding(
              padding: const EdgeInsets.only(top: 14, right: 6),
              child: Text(
                timeLabel,
                textAlign: TextAlign.right,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontFamily: 'monospace',
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: (isConflict || isNext)
                      ? scheme.primary
                      : scheme.onSurfaceVariant,
                  fontWeight:
                      (isConflict || isNext) ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 18,
            child: Column(
              children: [
                SizedBox(
                  height: 16,
                  child: isFirst
                      ? const SizedBox.shrink()
                      : Center(
                          child: Container(width: 1, color: hairline),
                        ),
                ),
                Container(
                  width: (isConflict || isNext) ? 10 : 8,
                  height: (isConflict || isNext) ? 10 : 8,
                  decoration: BoxDecoration(
                    color: (isConflict || isNext || task.isCompleted)
                        ? dotColor
                        : scheme.surface,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: dotColor,
                      width: 1.5,
                    ),
                  ),
                ),
                Expanded(
                  child: isLast
                      ? const SizedBox.shrink()
                      : Center(
                          child: Container(width: 1, color: hairline),
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 8),
              child: _TaskFlatTile(
                task: task,
                isConflict: isConflict,
                onTap: onTap,
                onToggle: onToggle,
                onQuickReschedule: onQuickReschedule,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.label,
    required this.count,
  });

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Text(
            '$count',
            style: theme.textTheme.labelSmall?.copyWith(
              fontFamily: 'monospace',
              fontFeatures: const [FontFeature.tabularFigures()],
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Divider(height: 1, color: theme.dividerColor)),
      ],
    );
  }
}

class _TaskFlatTile extends StatelessWidget {
  const _TaskFlatTile({
    required this.task,
    required this.isConflict,
    required this.onTap,
    required this.onToggle,
    required this.onQuickReschedule,
  });

  final TaskEntity task;
  final bool isConflict;
  final VoidCallback onTap;
  final VoidCallback onToggle;
  final VoidCallback onQuickReschedule;

  Color _priorityColor(BuildContext context) {
    final status = context.statusColors;
    return switch (task.priority) {
      TaskPriority.high => status.highPriority,
      TaskPriority.medium => status.mediumPriority,
      TaskPriority.low => status.lowPriority,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = isConflict
        ? scheme.primary.withValues(alpha: isDark ? 0.6 : 0.5)
        : scheme.outlineVariant;

    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            children: [
              InkResponse(
                onTap: onToggle,
                radius: 20,
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(
                    task.isCompleted
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 20,
                    color: task.isCompleted
                        ? scheme.primary
                        : _priorityColor(context),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        decoration: task.isCompleted
                            ? TextDecoration.lineThrough
                            : TextDecoration.none,
                        color: task.isCompleted
                            ? scheme.onSurfaceVariant
                            : scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Text(
                          task.category.label,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        if (isConflict) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.primary.withValues(
                                alpha: isDark ? 0.18 : 0.1,
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'OVERLAP',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.primary,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onQuickReschedule,
                tooltip: 'Reschedule',
                iconSize: 18,
                visualDensity: VisualDensity.compact,
                color: scheme.onSurfaceVariant,
                icon: const Icon(Icons.schedule_outlined),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyDayState extends StatelessWidget {
  const _EmptyDayState({
    required this.scheme,
    required this.isDark,
  });

  final ColorScheme scheme;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141416) : const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.event_available_outlined,
            size: 32,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(height: 10),
          Text(
            'No tasks scheduled',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Your timeline for this day is clear.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
