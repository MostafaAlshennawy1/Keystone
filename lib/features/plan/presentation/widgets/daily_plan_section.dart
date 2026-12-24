import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../tasks/domain/entities/task_entity.dart';
import '../../domain/plan_generator.dart';
import '../cubit/daily_plan_cubit.dart';
import '../cubit/daily_plan_state.dart';
import 'plan_slot_picker_sheet.dart';

/// Keystone's flat Carbon / Bone / Ember 3-slot daily plan section.
class DailyPlanSection extends StatelessWidget {
  const DailyPlanSection({
    super.key,
    required this.allTasks,
    this.onToggleTaskComplete,
    this.onOpenTask,
  });

  final List<TaskEntity> allTasks;
  final ValueChanged<String>? onToggleTaskComplete;
  final ValueChanged<String>? onOpenTask;

  static const Color _ember = Color(0xFFF2EFE9);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final emberColor =
        theme.brightness == Brightness.dark ? _ember : scheme.primary;

    return BlocBuilder<DailyPlanCubit, DailyPlanState>(
      builder: (context, state) {
        final slots = state is DailyPlanLoaded ? state.slots : const <PlanSlotItem>[];
        final carriedOverCount =
            state is DailyPlanLoaded ? state.carriedOverCount : 0;

        int? activeSlotIndex;
        for (var i = 0; i < PlanGenerator.maxSlots; i++) {
          final slot = _findSlot(slots, i);
          if (slot != null && !slot.isDone) {
            activeSlotIndex = i;
            break;
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PlanHeader(
              slotCount: slots.length,
              carriedOverCount: carriedOverCount,
              emberColor: emberColor,
            ),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < PlanGenerator.maxSlots; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        indent: 16,
                        endIndent: 16,
                        color: theme.dividerColor,
                      ),
                    _PlanSlotRow(
                      slotIndex: i,
                      slot: _findSlot(slots, i),
                      isActive: activeSlotIndex == i,
                      emberColor: emberColor,
                      onToggleDone: () {
                        context.read<DailyPlanCubit>().toggleSlotDone(
                          i,
                          onTaskSync: (taskId, isDone) {
                            final callback = onToggleTaskComplete;
                            if (callback == null) return;
                            TaskEntity? match;
                            for (final task in allTasks) {
                              if (task.id == taskId && !task.isDeleted) {
                                match = task;
                                break;
                              }
                            }
                            if (match != null && match.isCompleted != isDone) {
                              callback(taskId);
                            }
                          },
                        );
                      },
                      onTap: () {
                        final cubit = context.read<DailyPlanCubit>();
                        final currentSlot = _findSlot(slots, i);
                        PlanSlotPickerSheet.show(
                          context,
                          slotIndex: i,
                          currentSlot: currentSlot,
                          allSlots: slots,
                          allTasks: allTasks,
                          onSelectTask: (task) =>
                              cubit.assignTaskToSlot(i, task),
                          onClearSlot: currentSlot == null
                              ? null
                              : () => cubit.clearSlot(i),
                          onOpenTask: onOpenTask,
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
            if (state is DailyPlanError) ...[
              const SizedBox(height: 8),
              Text(
                state.message,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.error,
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  static PlanSlotItem? _findSlot(List<PlanSlotItem> slots, int index) {
    for (final slot in slots) {
      if (slot.slotIndex == index) return slot;
    }
    return null;
  }
}

class _PlanHeader extends StatelessWidget {
  const _PlanHeader({
    required this.slotCount,
    required this.carriedOverCount,
    required this.emberColor,
  });

  final int slotCount;
  final int carriedOverCount;
  final Color emberColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Row(
      children: [
        Text(
          'PLAN',
          style: theme.textTheme.labelMedium?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
          ),
        ),
        const Spacer(),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '$slotCount slots · ',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              TextSpan(
                text: '$carriedOverCount carried',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: carriedOverCount > 0
                      ? emberColor
                      : scheme.onSurfaceVariant,
                  fontWeight: carriedOverCount > 0
                      ? FontWeight.w700
                      : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PlanSlotRow extends StatelessWidget {
  const _PlanSlotRow({
    required this.slotIndex,
    required this.slot,
    required this.isActive,
    required this.emberColor,
    required this.onToggleDone,
    required this.onTap,
  });

  final int slotIndex;
  final PlanSlotItem? slot;
  final bool isActive;
  final Color emberColor;
  final VoidCallback onToggleDone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final indexLabel = '0${slotIndex + 1}';

    if (slot == null) {
      return InkWell(
        onTap: onTap,
        borderRadius: _rowRadius(slotIndex),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: Text(
                  indexLabel,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Pick a task for slot ${slotIndex + 1}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Icon(
                Icons.add,
                size: 16,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
              ),
            ],
          ),
        ),
      );
    }

    final item = slot!;
    final showCarried = item.carriedFrom != null && !item.isDone;

    return InkWell(
      onTap: onTap,
      borderRadius: _rowRadius(slotIndex),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: Text(
                indexLabel,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: isActive ? emberColor : scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: item.isDone
                      ? scheme.onSurfaceVariant
                      : scheme.onSurface,
                  decoration: item.isDone ? TextDecoration.lineThrough : null,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (showCarried) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: emberColor.withValues(alpha: 0.45),
                  ),
                ),
                child: Text(
                  'carried',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: emberColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            if (isActive) ...[
              const SizedBox(width: 8),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: emberColor,
                  shape: BoxShape.circle,
                ),
              ),
            ],
            const SizedBox(width: 8),
            InkWell(
              onTap: onToggleDone,
              customBorder: const CircleBorder(),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(
                  item.isDone
                      ? Icons.check_box
                      : Icons.check_box_outline_blank,
                  size: 20,
                  color: item.isDone
                      ? scheme.onSurfaceVariant
                      : (isActive ? emberColor : scheme.onSurfaceVariant),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static BorderRadius _rowRadius(int index) {
    if (index == 0) {
      return const BorderRadius.vertical(top: Radius.circular(16));
    }
    if (index == PlanGenerator.maxSlots - 1) {
      return const BorderRadius.vertical(bottom: Radius.circular(16));
    }
    return BorderRadius.zero;
  }
}
