import 'package:flutter/material.dart';

import '../../domain/entities/task_entity.dart';

/// Displays a flat, hairline task row matching the Keystone preview design:
/// `16×16` rounded-md checkbox, `14px` title, and mono `P1`/`P2`/`P3` tag.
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

  static String priorityCode(TaskPriority priority) => switch (priority) {
    TaskPriority.high => 'P1',
    TaskPriority.medium => 'P2',
    TaskPriority.low => 'P3',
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
    final isDark = theme.brightness == Brightness.dark;

    final dividerColor =
        isDark ? const Color(0xFF1E1E21) : const Color(0xFFE5E0D6);
    final titleColor = isDark
        ? const Color(0xFFE7E3DC)
        : const Color(0xFF171614);
    final dimColor = isDark
        ? const Color(0xFF5E5D59)
        : const Color(0xFF8E8A82);
    final checkboxBorder = isDark
        ? const Color(0xFF444340)
        : const Color(0xFFB5B0A8);
    final checkedBg = isDark
        ? const Color(0xFFF2EFE9)
        : const Color(0xFF171614);
    final checkedFg = isDark
        ? const Color(0xFF0D0D0E)
        : const Color(0xFFF6F3EE);

    return Opacity(
      opacity: task.isCompleted ? 0.50 : 1.0,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: dividerColor, width: 1),
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            hoverColor: theme.colorScheme.onSurface.withValues(alpha: 0.04),
            highlightColor: theme.colorScheme.onSurface.withValues(alpha: 0.06),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  GestureDetector(
                    key: ValueKey('task-checkbox-${task.id}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: onToggleComplete,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: task.isCompleted ? checkedBg : Colors.transparent,
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: task.isCompleted ? checkedBg : checkboxBorder,
                            width: 1.2,
                          ),
                        ),
                        child: task.isCompleted
                            ? Icon(
                                Icons.check_rounded,
                                size: 12,
                                color: checkedFg,
                              )
                            : null,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      task.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        color: titleColor,
                        decoration: task.isCompleted
                            ? TextDecoration.lineThrough
                            : null,
                        decorationColor: titleColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    priorityCode(task.priority),
                    style: TextStyle(
                      fontSize: 12,
                      fontFamily: 'monospace',
                      color: dimColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
