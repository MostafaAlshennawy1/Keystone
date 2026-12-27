import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../features/tasks/domain/entities/task_entity.dart';
import 'reminder_alert_controller.dart';

/// Monochrome Bone/Carbon floating banner for active in-app task reminders.
class ReminderAlertBanner extends StatelessWidget {
  const ReminderAlertBanner({
    super.key,
    required this.controller,
  });

  final ReminderAlertController controller;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TaskEntity?>(
      valueListenable: controller.activeAlert,
      builder: (context, task, _) {
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, -0.25),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            );
          },
          child: task == null
              ? const SizedBox.shrink(key: ValueKey('reminder.empty'))
              : SafeArea(
                  key: ValueKey('reminder.${task.id}'),
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: _BannerCard(
                      task: task,
                      onDone: controller.markDone,
                      onSnooze: controller.snooze10m,
                      onDismiss: controller.dismiss,
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({
    required this.task,
    required this.onDone,
    required this.onSnooze,
    required this.onDismiss,
  });

  final TaskEntity task;
  final VoidCallback onDone;
  final VoidCallback onSnooze;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF141416) : const Color(0xFFFFFFFF);
    final hairline = isDark ? const Color(0xFF2B2B30) : const Color(0xFFE5E0D6);
    final ink = isDark ? const Color(0xFFF2EFE9) : const Color(0xFF171614);
    final muted = isDark ? const Color(0xFF8E8C88) : const Color(0xFF6E6A63);
    final onInk = isDark ? const Color(0xFF0D0D0E) : const Color(0xFFFFFFFF);

    final due = task.dueDate;
    final dueLabel = due == null
        ? 'Scheduled reminder'
        : 'Due ${DateFormat.Hm().format(due.toLocal())}';

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(14),
      elevation: 6,
      shadowColor: Colors.black.withValues(alpha: isDark ? 0.45 : 0.14),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: hairline),
        ),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.notifications_active_outlined, size: 18, color: ink),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: ink,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        dueLabel,
                        style: TextStyle(
                          color: muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: onDismiss,
                  style: TextButton.styleFrom(
                    foregroundColor: muted,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 34),
                  ),
                  child: const Text('Dismiss'),
                ),
                const SizedBox(width: 4),
                OutlinedButton(
                  onPressed: onSnooze,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ink,
                    side: BorderSide(color: hairline),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 34),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text('Snooze 10m'),
                ),
                const SizedBox(width: 6),
                FilledButton(
                  onPressed: onDone,
                  style: FilledButton.styleFrom(
                    backgroundColor: ink,
                    foregroundColor: onInk,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    minimumSize: const Size(0, 34),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text('Done'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
