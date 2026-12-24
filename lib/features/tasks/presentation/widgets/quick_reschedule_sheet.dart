import 'package:flutter/material.dart';

import '../../domain/entities/task_entity.dart';
import '../../domain/task_due_time.dart';

/// Flat Carbon / Bone / Ember modal bottom sheet offering one-tap rescheduling
/// actions while preserving time-of-day when moving to Today / Tomorrow /
/// Next Week.
class QuickRescheduleSheet extends StatelessWidget {
  const QuickRescheduleSheet({
    super.key,
    required this.task,
    required this.onReschedule,
    this.now,
  });

  final TaskEntity task;
  final ValueChanged<DateTime?> onReschedule;
  final DateTime? now;

  static Future<void> show(
    BuildContext context, {
    required TaskEntity task,
    required ValueChanged<DateTime?> onReschedule,
    DateTime? now,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      builder: (_) => QuickRescheduleSheet(
        task: task,
        onReschedule: onReschedule,
        now: now,
      ),
    );
  }

  DateTime _withDatePreservingTime(DateTime targetDate) {
    final existing = task.dueDate;
    if (existing != null && hasExplicitTime(existing)) {
      final local = existing.toLocal();
      return DateTime(
        targetDate.year,
        targetDate.month,
        targetDate.day,
        local.hour,
        local.minute,
      );
    }
    return DateTime(targetDate.year, targetDate.month, targetDate.day);
  }

  void _apply(BuildContext context, DateTime? newDue) {
    onReschedule(newDue);
    Navigator.of(context).maybePop();
  }

  Future<void> _pickTime(BuildContext context) async {
    final baseNow = (now ?? DateTime.now()).toLocal();
    final baseDate = (task.dueDate ?? baseNow).toLocal();
    final initial = TimeOfDay(hour: baseDate.hour, minute: baseDate.minute);

    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
    );
    if (picked == null || !context.mounted) return;

    final updated = DateTime(
      baseDate.year,
      baseDate.month,
      baseDate.day,
      picked.hour,
      picked.minute,
    );
    _apply(context, updated);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final baseNow = (now ?? DateTime.now()).toLocal();
    final today = DateTime(baseNow.year, baseNow.month, baseNow.day);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Reschedule',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              task.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _RescheduleChip(
                  icon: Icons.today_outlined,
                  label: 'Today',
                  onTap: () => _apply(context, _withDatePreservingTime(today)),
                ),
                _RescheduleChip(
                  icon: Icons.wb_sunny_outlined,
                  label: 'Tomorrow',
                  onTap: () => _apply(
                    context,
                    _withDatePreservingTime(today.add(const Duration(days: 1))),
                  ),
                ),
                _RescheduleChip(
                  icon: Icons.date_range_outlined,
                  label: 'Next Week',
                  onTap: () => _apply(
                    context,
                    _withDatePreservingTime(today.add(const Duration(days: 7))),
                  ),
                ),
                _RescheduleChip(
                  icon: Icons.more_time_outlined,
                  label: '+1 hour',
                  onTap: () => _apply(
                    context,
                    (task.dueDate?.toLocal() ?? baseNow)
                        .add(const Duration(hours: 1)),
                  ),
                ),
                _RescheduleChip(
                  icon: Icons.forward_outlined,
                  label: '+1 day',
                  onTap: () => _apply(
                    context,
                    (task.dueDate?.toLocal() ?? baseNow)
                        .add(const Duration(days: 1)),
                  ),
                ),
                _RescheduleChip(
                  icon: Icons.schedule_outlined,
                  label: 'Pick time',
                  isAccent: true,
                  onTap: () => _pickTime(context),
                ),
                _RescheduleChip(
                  icon: Icons.event_busy_outlined,
                  label: 'Clear date',
                  isDestructive: true,
                  onTap: () => _apply(context, null),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RescheduleChip extends StatelessWidget {
  const _RescheduleChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isAccent = false,
    this.isDestructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isAccent;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final Color bgColor;
    final Color borderColor;
    final Color fgColor;

    if (isAccent) {
      bgColor = scheme.primary.withValues(alpha: isDark ? 0.14 : 0.08);
      borderColor = scheme.primary.withValues(alpha: 0.45);
      fgColor = scheme.primary;
    } else if (isDestructive) {
      bgColor = scheme.error.withValues(alpha: isDark ? 0.12 : 0.06);
      borderColor = scheme.error.withValues(alpha: 0.35);
      fgColor = scheme.error;
    } else {
      bgColor = isDark ? const Color(0xFF1B1B1E) : const Color(0xFFF6F3EE);
      borderColor = scheme.outlineVariant;
      fgColor = scheme.onSurface;
    }

    return Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: borderColor),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: fgColor),
              const SizedBox(width: 6),
              Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: fgColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
