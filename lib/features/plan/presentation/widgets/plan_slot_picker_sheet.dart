import 'package:flutter/material.dart';

import '../../../tasks/domain/entities/task_entity.dart';
import '../../domain/plan_generator.dart';

/// Flat Carbon / Bone / Ember bottom sheet for assigning, swapping, opening,
/// or clearing a daily plan slot.
class PlanSlotPickerSheet extends StatelessWidget {
  const PlanSlotPickerSheet({
    super.key,
    required this.slotIndex,
    required this.allSlots,
    required this.allTasks,
    required this.onSelectTask,
    this.currentSlot,
    this.onClearSlot,
    this.onOpenTask,
    this.onCreateTask,
  });

  final int slotIndex;
  final PlanSlotItem? currentSlot;
  final List<PlanSlotItem> allSlots;
  final List<TaskEntity> allTasks;
  final ValueChanged<TaskEntity> onSelectTask;
  final VoidCallback? onClearSlot;
  final ValueChanged<String>? onOpenTask;
  final VoidCallback? onCreateTask;

  static Future<void> show(
    BuildContext context, {
    required int slotIndex,
    required List<PlanSlotItem> allSlots,
    required List<TaskEntity> allTasks,
    required ValueChanged<TaskEntity> onSelectTask,
    PlanSlotItem? currentSlot,
    VoidCallback? onClearSlot,
    ValueChanged<String>? onOpenTask,
    VoidCallback? onCreateTask,
  }) {
    final theme = Theme.of(context);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => PlanSlotPickerSheet(
        slotIndex: slotIndex,
        currentSlot: currentSlot,
        allSlots: allSlots,
        allTasks: allTasks,
        onSelectTask: onSelectTask,
        onClearSlot: onClearSlot,
        onOpenTask: onOpenTask,
        onCreateTask: onCreateTask,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final openTasks = allTasks
        .where((task) => !task.isDeleted && !task.isCompleted)
        .toList(growable: false);

    final slotByTaskId = <String, int>{
      for (final slot in allSlots)
        if (slot.taskId != null) slot.taskId!: slot.slotIndex,
    };

    final slotLabel = '0${slotIndex + 1}';

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 36,
                height: 3,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Row(
                children: [
                  Text(
                    'SLOT $slotLabel',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.4,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      currentSlot == null ? 'Pick a task' : 'Swap or manage',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (currentSlot != null) ...[
              Divider(height: 1, color: theme.dividerColor),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    if (currentSlot!.taskId != null && onOpenTask != null)
                      Expanded(
                        child: TextButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            onOpenTask!(currentSlot!.taskId!);
                          },
                          icon: const Icon(Icons.open_in_new, size: 16),
                          label: const Text('Open task'),
                          style: TextButton.styleFrom(
                            foregroundColor: scheme.onSurface,
                            alignment: Alignment.centerLeft,
                          ),
                        ),
                      ),
                    if (onClearSlot != null)
                      TextButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop();
                          onClearSlot!();
                        },
                        icon: const Icon(Icons.close, size: 16),
                        label: const Text('Clear slot'),
                        style: TextButton.styleFrom(
                          foregroundColor: scheme.primary,
                        ),
                      ),
                  ],
                ),
              ),
            ],
            Divider(height: 1, color: theme.dividerColor),
            if (openTasks.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 32,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'No open tasks available.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (onCreateTask != null) ...[
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop();
                          onCreateTask!();
                        },
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Create your first task'),
                      ),
                    ],
                  ],
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: openTasks.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    indent: 20,
                    endIndent: 20,
                    color: theme.dividerColor,
                  ),
                  itemBuilder: (context, index) {
                    final task = openTasks[index];
                    final assignedSlot = slotByTaskId[task.id];
                    final isCurrentSlot = assignedSlot == slotIndex;
                    final inOtherSlot =
                        assignedSlot != null && assignedSlot != slotIndex;

                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 2,
                      ),
                      onTap: () {
                        Navigator.of(context).pop();
                        onSelectTask(task);
                      },
                      title: Text(
                        task.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: isCurrentSlot
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                      subtitle: Text(
                        '${task.category.label} · ${task.priority.label}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      trailing: isCurrentSlot
                          ? _SlotTag(
                              label: 'current',
                              color: scheme.primary,
                            )
                          : inOtherSlot
                              ? _SlotTag(
                                  label: 'in 0${assignedSlot + 1}',
                                  color: scheme.onSurfaceVariant,
                                )
                              : null,
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SlotTag extends StatelessWidget {
  const _SlotTag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
