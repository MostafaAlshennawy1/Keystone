import 'package:flutter/material.dart';

import '../../domain/entities/task_entity.dart';
import '../../domain/task_due_time.dart';

/// Displays a flat, hairline task row matching the Keystone preview design
/// with balanced hover framing around the checkbox and mono `P1`/`P2`/`P3` tag.
class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.task,
    required this.onToggleComplete,
    required this.onTap,
    required this.onDelete,
    this.onLongPress,
  });

  final TaskEntity task;
  final VoidCallback onToggleComplete;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback? onLongPress;

  static String priorityCode(TaskPriority priority) => switch (priority) {
    TaskPriority.high => 'P1',
    TaskPriority.medium => 'P2',
    TaskPriority.low => 'P3',
  };

  static Color categoryColor(TaskCategory category, ColorScheme scheme) =>
      switch (category) {
        TaskCategory.work => const Color(0xFFC9C5BD),
        TaskCategory.study => const Color(0xFFF2EFE9),
        TaskCategory.personal => const Color(0xFF7FA695),
        TaskCategory.urgent => const Color(0xFFF2EFE9),
        TaskCategory.general => scheme.secondary,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final dividerColor =
        isDark ? const Color(0xFF1E1E21) : const Color(0xFFE5E0D6);
    final titleColor =
        isDark ? const Color(0xFFEAE6DF) : const Color(0xFF171614);
    final dimColor =
        isDark ? const Color(0xFF6E6C67) : const Color(0xFF7C776F);
    final checkboxBorder =
        isDark ? const Color(0xFF4A4945) : const Color(0xFFB5B0A8);
    final checkedBg =
        isDark ? const Color(0xFFF2EFE9) : const Color(0xFF171614);
    final checkedFg =
        isDark ? const Color(0xFF0D0D0E) : const Color(0xFFF6F3EE);

    return Opacity(
      opacity: task.isCompleted ? 0.52 : 1.0,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: dividerColor, width: 1),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              onLongPress: onLongPress,
              borderRadius: BorderRadius.circular(10),
              hoverColor: isDark
                  ? const Color(0xFFF2EFE9).withValues(alpha: 0.045)
                  : const Color(0xFF171614).withValues(alpha: 0.04),
              highlightColor: isDark
                  ? const Color(0xFFF2EFE9).withValues(alpha: 0.07)
                  : const Color(0xFF171614).withValues(alpha: 0.06),
              splashColor: Colors.transparent,
              child: Padding(
                padding: const EdgeInsets.only(
                  left: 0,
                  right: 10,
                  top: 0,
                  bottom: 0,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    GestureDetector(
                      key: ValueKey('task-checkbox-${task.id}'),
                      behavior: HitTestBehavior.opaque,
                      onTap: onToggleComplete,
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 10),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              width: 17,
                              height: 17,
                              decoration: BoxDecoration(
                                color: task.isCompleted
                                    ? checkedBg
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(
                                  color: task.isCompleted
                                      ? checkedBg
                                      : checkboxBorder,
                                  width: 1.25,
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
                      ),
                    ),
                    Expanded(
                      child: Text(
                        task.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 14,
                          height: 1.35,
                          fontWeight: FontWeight.w400,
                          letterSpacing: -0.1,
                          color: titleColor,
                          decoration: task.isCompleted
                              ? TextDecoration.lineThrough
                              : null,
                          decorationColor: titleColor.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                    if ((task.description != null &&
                            task.description!.trim().isNotEmpty) ||
                        task.subtasks.any((s) => s.hasNote)) ...[
                      const SizedBox(width: 6),
                      Icon(
                        Icons.notes_rounded,
                        size: 13,
                        color: dimColor,
                      ),
                    ],
                    if (task.estimatedMinutes != null &&
                        task.estimatedMinutes! > 0) ...[
                      const SizedBox(width: 6),
                      Text(
                        '~${task.estimatedMinutes}m',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontFamily: 'monospace',
                          color: dimColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                    if (hasExplicitTime(task.dueDate)) ...[
                      const SizedBox(width: 10),
                      Text(
                        formatDueTime(task.dueDate!),
                        style: TextStyle(
                          fontSize: 11,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w400,
                          letterSpacing: 0.2,
                          color: dimColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                    const SizedBox(width: 10),
                    Text(
                      priorityCode(task.priority),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.4,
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
      ),
    );
  }
}
