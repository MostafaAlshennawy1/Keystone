import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/entities/task_entity.dart';

/// Displays a summary card for a single [TaskEntity] with completion,
/// priority, due date, sync badge, and delete actions.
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final description = task.description?.trim();
    final hasDescription = description != null && description.isNotEmpty;
    final dueDate = task.dueDate;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: task.isCompleted,
                onChanged: (_) => onToggleComplete(),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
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
                              : colorScheme.onSurface,
                        ),
                      ),
                    ),
                    if (hasDescription) ...[
                      const SizedBox(height: 4),
                      Text(
                        description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _PriorityChip(priority: task.priority),
                        if (dueDate != null)
                          _DueDateBadge(
                            dueDate: dueDate,
                            isCompleted: task.isCompleted,
                          ),
                        _SyncBadge(isSynced: task.isSynced),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Delete task',
                icon: Icon(
                  Icons.delete_outline,
                  color: colorScheme.onSurfaceVariant,
                ),
                onPressed: onDelete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PriorityChip extends StatelessWidget {
  const _PriorityChip({required this.priority});

  final TaskPriority priority;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (label, color) = switch (priority) {
      TaskPriority.low => (
        'Low',
        isDark ? Colors.teal.shade300 : Colors.teal.shade700,
      ),
      TaskPriority.medium => (
        'Medium',
        isDark ? Colors.orange.shade300 : Colors.orange.shade800,
      ),
      TaskPriority.high => (
        'High',
        isDark ? Colors.red.shade300 : Colors.red.shade700,
      ),
    };

    return Chip(
      label: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
      backgroundColor: color.withValues(alpha: 0.12),
      side: BorderSide(color: color.withValues(alpha: 0.3)),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 4),
    );
  }
}

class _DueDateBadge extends StatelessWidget {
  const _DueDateBadge({
    required this.dueDate,
    required this.isCompleted,
  });

  final DateTime dueDate;
  final bool isCompleted;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final localDue = dueDate.toLocal();
    final dueDay = DateTime(localDue.year, localDue.month, localDue.day);
    final isOverdue = !isCompleted && dueDay.isBefore(today);

    final color = isOverdue ? colorScheme.error : colorScheme.onSurfaceVariant;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.calendar_today_outlined, size: 14, color: color),
        const SizedBox(width: 4),
        Text(
          DateFormat.yMMMd().format(localDue),
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: color,
            fontWeight: isOverdue ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _SyncBadge extends StatelessWidget {
  const _SyncBadge({required this.isSynced});

  final bool isSynced;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isSynced
        ? (isDark ? Colors.green.shade300 : Colors.green.shade700)
        : (isDark ? Colors.amber.shade300 : Colors.amber.shade800);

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
