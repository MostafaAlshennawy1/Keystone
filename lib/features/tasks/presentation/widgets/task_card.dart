import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/liquid_glass.dart';
import '../../domain/entities/task_entity.dart';

/// Displays a Liquid Glass summary card for a single [TaskEntity] without
/// per-item [BackdropFilter] to sustain smooth 60fps scrolling.
class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.task,
    required this.onToggleComplete,
    required this.onTap,
    required this.onDelete,
  });

  final TaskEntity task;
  final VoidCallback onToggleComplete;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  Color _priorityColor(AppStatusColors statusColors) => switch (task.priority) {
    TaskPriority.low => statusColors.lowPriority,
    TaskPriority.medium => statusColors.mediumPriority,
    TaskPriority.high => statusColors.highPriority,
  };

  static Color categoryColor(TaskCategory category, ColorScheme scheme) =>
      switch (category) {
        TaskCategory.work => const Color(0xFFC9C5BD),
        TaskCategory.study => const Color(0xFFE05A2B),
        TaskCategory.personal => const Color(0xFF7FA695),
        TaskCategory.urgent => const Color(0xFFE05A2B),
        TaskCategory.general => scheme.secondary,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final statusColors = context.statusColors;
    final priorityColor = _priorityColor(statusColors);
    final catColor = categoryColor(task.category, colorScheme);
    final description = task.description?.trim();
    final hasDescription = description != null && description.isNotEmpty;
    final dueDate = task.dueDate;
    final completedSubtasks = task.completedSubtaskCount;

    return GlassContainer(
      enableBlur: false,
      lightweight: true,
      borderRadius: 20,
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          hoverColor: colorScheme.primary.withValues(alpha: 0.06),
          highlightColor: colorScheme.primary.withValues(alpha: 0.08),
          onTap: onTap,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 6, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Checkbox(
                          value: task.isCompleted,
                          onChanged: (_) => onToggleComplete(),
                          visualDensity: VisualDensity.compact,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Text(
                            task.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              decoration: task.isCompleted
                                  ? TextDecoration.lineThrough
                                  : null,
                              color: task.isCompleted
                                  ? colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.65)
                                  : colorScheme.onSurface,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Delete task',
                          icon: Icon(
                            Icons.delete_outline,
                            color: colorScheme.onSurfaceVariant.withValues(
                                alpha: task.isCompleted ? 0.65 : 1.0),
                          ),
                          onPressed: onDelete,
                        ),
                      ],
                    ),
                    if (hasDescription)
                      Padding(
                        padding: const EdgeInsets.only(
                          left: 42,
                          right: 12,
                          top: 2,
                        ),
                        child: Text(
                          description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant.withValues(
                                alpha: task.isCompleted ? 0.65 : 1.0),
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(
                        left: 42,
                        right: 8,
                        top: 10,
                      ),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _PriorityChip(
                            priority: task.priority,
                            color: priorityColor,
                            opacity: task.isCompleted ? 0.65 : 1.0,
                          ),
                          _CategoryChip(
                            category: task.category,
                            color: catColor,
                            opacity: task.isCompleted ? 0.65 : 1.0,
                          ),
                          if (dueDate != null)
                            _DueDateBadge(
                              dueDate: dueDate,
                              isCompleted: task.isCompleted,
                              opacity: task.isCompleted ? 0.65 : 1.0,
                            ),
                          if (task.recurrence != TaskRecurrence.none)
                            Tooltip(
                              message: 'Repeats ${task.recurrence.label}',
                              child: Icon(
                                Icons.repeat_rounded,
                                size: 16,
                                color: colorScheme.primary.withValues(
                                    alpha: task.isCompleted ? 0.65 : 1.0),
                              ),
                            ),
                          if (task.reminderMinutes != null && !task.isCompleted)
                            Tooltip(
                              message: 'Reminder set',
                              child: Icon(
                                Icons.notifications_active_outlined,
                                size: 16,
                                color: statusColors.pending.withValues(
                                    alpha: task.isCompleted ? 0.65 : 1.0),
                              ),
                            ),
                          _SyncBadge(
                            isSynced: task.isSynced,
                            opacity: task.isCompleted ? 0.65 : 1.0,
                          ),
                        ],
                      ),
                    ),
                    if (task.subtasks.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(
                          left: 42,
                          right: 12,
                          top: 8,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: LinearProgressIndicator(
                                borderRadius: BorderRadius.circular(999),
                                value: task.subtaskProgress,
                                minHeight: 5,
                                  backgroundColor: colorScheme.onSurface
                                      .withValues(alpha: 0.1 * (task.isCompleted ? 0.65 : 1.0)),
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    catColor.withValues(alpha: task.isCompleted ? 0.65 : 1.0),
                                  ),
                                ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '$completedSubtasks/${task.subtasks.length}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurfaceVariant.withValues(alpha: task.isCompleted ? 0.65 : 1.0),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                top: 12,
                bottom: 12,
                width: 4,
                child: Container(
                  decoration: BoxDecoration(
                    color: priorityColor.withValues(alpha: task.isCompleted ? 0.65 : 1.0),
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(4),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: priorityColor.withValues(alpha: 0.48 * (task.isCompleted ? 0.65 : 1.0)),
                        blurRadius: 8,
                      ),
                    ],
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

class _PriorityChip extends StatelessWidget {
  const _PriorityChip({required this.priority, required this.color, this.opacity = 1.0});

  final TaskPriority priority;
  final Color color;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final label = switch (priority) {
      TaskPriority.low => 'Low',
      TaskPriority.medium => 'Medium',
      TaskPriority.high => 'High',
    };

    final effectiveColor = color.withValues(alpha: opacity);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14 * opacity),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.32 * opacity)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: effectiveColor,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.category, required this.color, this.opacity = 1.0});

  final TaskCategory category;
  final Color color;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = color.withValues(alpha: opacity);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14 * opacity),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.32 * opacity)),
      ),
      child: Text(
        category.label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: effectiveColor,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _DueDateBadge extends StatelessWidget {
  const _DueDateBadge({required this.dueDate, required this.isCompleted, this.opacity = 1.0});

  static final DateFormat _dueDateFormat = DateFormat.yMMMd();

  final DateTime dueDate;
  final bool isCompleted;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final statusColors = context.statusColors;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final localDue = dueDate.toLocal();
    final dueDay = DateTime(localDue.year, localDue.month, localDue.day);
    final isOverdue = !isCompleted && dueDay.isBefore(today);

    final color = (isOverdue
        ? statusColors.overdue
        : colorScheme.onSurfaceVariant).withValues(alpha: opacity);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isOverdue
            ? statusColors.overdue.withValues(alpha: 0.12 * opacity)
            : colorScheme.surfaceContainerHighest.withValues(alpha: 0.32 * opacity),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.calendar_today_outlined, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            _dueDateFormat.format(localDue),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: isOverdue ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _SyncBadge extends StatelessWidget {
  const _SyncBadge({required this.isSynced, this.opacity = 1.0});

  final bool isSynced;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final statusColors = context.statusColors;
    final color = (isSynced ? statusColors.synced : statusColors.pending).withValues(alpha: opacity);

    return Tooltip(
      message: isSynced ? 'Synced' : 'Pending sync',
      child: Icon(
        isSynced ? Icons.cloud_done_outlined : Icons.cloud_upload_outlined,
        size: 18,
        color: color,
      ),
    );
  }
}
