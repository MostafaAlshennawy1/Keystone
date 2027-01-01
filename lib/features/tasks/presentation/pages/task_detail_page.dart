import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/local_database.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/liquid_glass.dart';
import '../../../focus/presentation/focus_launch_args.dart';
import '../../domain/entities/task_entity.dart';
import '../../domain/task_due_time.dart';
import '../cubit/tasks_cubit.dart';
import '../cubit/tasks_state.dart';
import '../widgets/subtask_editor_list.dart';
import '../widgets/task_card.dart';
import '../widgets/task_form_bottom_sheet.dart';
import '../widgets/task_notes_sheet.dart';

/// Displays full Liquid Glass details for a single task and supports cold-start
/// deep links (`/tasks/:id`) by fetching directly via [TasksCubit.getTaskById].
class TaskDetailPage extends StatefulWidget {
  const TaskDetailPage({super.key, required this.taskId});

  final String taskId;

  @override
  State<TaskDetailPage> createState() => _TaskDetailPageState();
}

class _TaskDetailPageState extends State<TaskDetailPage> {
  TaskEntity? _task;
  List<String> _tags = const [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadTask();
  }

  Future<void> _loadTags(String taskId) async {
    if (!sl.isRegistered<LocalDatabase>()) return;
    try {
      final raw = await sl<LocalDatabase>().getSetting('task.tags.$taskId');
      if (raw == null || raw.isEmpty) {
        if (mounted) setState(() => _tags = const []);
        return;
      }
      final decoded = jsonDecode(raw);
      if (decoded is List && mounted) {
        setState(() {
          _tags = decoded.whereType<String>().toList(growable: false);
        });
      }
    } catch (_) {}
  }

  Future<void> _loadTask() async {
    final fetched = await context.read<TasksCubit>().getTaskById(widget.taskId);
    if (!mounted) return;
    setState(() {
      _task = fetched;
      _isLoading = false;
    });
    if (fetched != null) {
      await _loadTags(fetched.id);
    }
  }

  Future<void> _confirmAndDeleteTask(TaskEntity task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final colorScheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: const Text('Delete task?'),
          content: Text('Are you sure you want to delete "${task.title}"?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.error,
                foregroundColor: colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    final cubit = context.read<TasksCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final deleted = await cubit.deleteTask(task.id);
    if (!mounted || !deleted) return;

    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.home);
    }

    // Item 47: offer the same Undo action when deleting from the detail page.
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Deleted "${task.title}"'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () {
              cubit.restoreTask(task);
            },
          ),
        ),
      );
  }

  void _syncFromState(TasksLoaded state) {
    if (state.actionErrorMessage != null) {
      final messenger = ScaffoldMessenger.of(context);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(state.actionErrorMessage!),
          ),
        );
      context.read<TasksCubit>().clearActionError();
    }

    final matched = state.taskById(widget.taskId);

    if (matched != _task || _isLoading) {
      setState(() {
        _task = matched;
        _isLoading = false;
      });
      if (matched != null) {
        unawaited(_loadTags(matched.id));
      }
    }
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final task = _task;

    return BlocListener<TasksCubit, TasksState>(
      listener: (context, state) {
        if (state is TasksLoaded) {
          _syncFromState(state);
        }
      },
      child: LiquidGlassBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 780),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                      child: GlassContainer(
                        borderRadius: 20,
                        blurSigma: 14,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: 'Back',
                              icon: const Icon(Icons.arrow_back_rounded),
                              onPressed: _goBack,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                'Task Details',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            if (task != null) ...[
                              IconButton(
                                tooltip: 'Edit task',
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () => TaskFormBottomSheet.show(
                                  context,
                                  initialTask: task,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Delete task',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => _confirmAndDeleteTask(task),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: _isLoading
                          ? const Center(child: CircularProgressIndicator())
                          : task == null
                          ? _TaskNotFoundView(onBackHome: _goBack)
                          : _TaskDetailContent(
                              task: task,
                              tags: _tags,
                              onToggleComplete: () => context
                                  .read<TasksCubit>()
                                  .toggleComplete(task.id),
                              onEdit: () => TaskFormBottomSheet.show(
                                context,
                                initialTask: task,
                              ),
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

class _TaskDetailContent extends StatelessWidget {
  const _TaskDetailContent({
    required this.task,
    this.tags = const [],
    required this.onToggleComplete,
    required this.onEdit,
  });

  static final DateFormat _dateFormat = DateFormat.yMMMd();
  static final DateFormat _dateTimeFormat = DateFormat.yMMMd().add_Hm();

  final TaskEntity task;
  final List<String> tags;
  final VoidCallback onToggleComplete;
  final VoidCallback onEdit;

  String _reminderLabel(int? minutes) {
    if (minutes == null) return 'Off';
    if (minutes == 0) return 'At due time';
    if (minutes == 60) return '1 hour before';
    if (minutes == 1440) return '1 day before';
    return '$minutes min before';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final statusColors = context.statusColors;
    final catColor = TaskCard.categoryColor(task.category, colorScheme);
    final description = task.description?.trim();
    final hasDescription = description != null && description.isNotEmpty;
    final dueDate = task.dueDate;

    final now = DateTime.now();
    final localDue = dueDate?.toLocal();
    final isOverdue = isTaskOverdue(
      dueDate,
      isCompleted: task.isCompleted,
      now: now,
    );
    final dueDisplayValue = localDue == null
        ? 'None'
        : hasExplicitTime(localDue)
        ? '${_dateFormat.format(localDue)} · ${formatDueTime(localDue)}'
        : _dateFormat.format(localDue);

    final (priorityLabel, priorityColor) = switch (task.priority) {
      TaskPriority.low => ('Low Priority', statusColors.lowPriority),
      TaskPriority.medium => ('Medium Priority', statusColors.mediumPriority),
      TaskPriority.high => ('High Priority', statusColors.highPriority),
    };

    final syncColor = task.isSynced
        ? statusColors.synced
        : statusColors.pending;
    final syncLabel = task.isSynced ? 'Synced' : 'Pending sync';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        GlassContainer(
          enableBlur: false,
          borderRadius: 24,
          blurSigma: 14,
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        decoration: task.isCompleted
                            ? TextDecoration.lineThrough
                            : null,
                        color: task.isCompleted
                            ? colorScheme.onSurfaceVariant
                            : colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _DetailBadge(
                          icon: Icons.flag_outlined,
                          label: priorityLabel,
                          color: priorityColor,
                        ),
                        _DetailBadge(
                          icon: Icons.category_outlined,
                          label: task.category.label,
                          color: catColor,
                        ),
                        if (task.recurrence != TaskRecurrence.none)
                          _DetailBadge(
                            icon: Icons.repeat_rounded,
                            label: task.recurrence.label,
                            color: colorScheme.primary,
                          ),
                        if (task.reminderMinutes != null)
                          _DetailBadge(
                            icon: Icons.notifications_active_outlined,
                            label: _reminderLabel(task.reminderMinutes),
                            color: statusColors.pending,
                          ),
                        _DetailBadge(
                          icon: task.isSynced
                              ? Icons.cloud_done_outlined
                              : Icons.cloud_upload_outlined,
                          label: syncLabel,
                          color: syncColor,
                        ),
                        if (isOverdue)
                          _DetailBadge(
                            icon: Icons.warning_amber_rounded,
                            label: 'Overdue',
                            color: statusColors.overdue,
                          ),
                      ],
                    ),
                    if (tags.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final tag in tags)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: colorScheme.outlineVariant,
                                ),
                              ),
                              child: Text(
                                tag,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    InkWell(
                      onTap: () {
                        final cubit = context.read<TasksCubit>();
                        TaskNotesSheet.show(
                          context,
                          task: task,
                          onSave: (note) {
                            unawaited(
                              cubit.updateTask(
                                task.copyWith(
                                  description: note,
                                  clearDescription: note == null,
                                  updatedAt: DateTime.now().toUtc(),
                                ),
                              ),
                            );
                          },
                        );
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest.withValues(
                            alpha: 0.45,
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: colorScheme.outlineVariant.withValues(
                              alpha: 0.7,
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.notes_rounded,
                                  size: 16,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'NOTES',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  hasDescription ? 'Edit' : 'Add',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colorScheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              hasDescription
                                  ? description
                                  : 'Tap to add notes for this task...',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: hasDescription
                                    ? colorScheme.onSurface
                                    : colorScheme.onSurfaceVariant,
                                fontStyle: hasDescription
                                    ? FontStyle.normal
                                    : FontStyle.italic,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                color: colorScheme.outlineVariant.withValues(alpha: 0.4),
              ),
              SwitchListTile(
                value: task.isCompleted,
                onChanged: (_) => onToggleComplete(),
                title: Text(
                  task.isCompleted ? 'Completed' : 'Active',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  task.isCompleted
                      ? 'Tap to mark this task as active'
                      : 'Tap to mark this task as completed',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        GlassContainer(
          enableBlur: false,
          borderRadius: 24,
          blurSigma: 14,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: SubtaskEditorList(
            subtasks: task.subtasks,
            onChanged: (updated) {
              context.read<TasksCubit>().updateSubtasks(task, updated);
            },
            onToggle: (sub) {
              context.read<TasksCubit>().toggleSubtask(task, sub.id);
            },
            onPromote: (sub) async {
              final promoted = await context
                  .read<TasksCubit>()
                  .promoteSubtaskToTask(task, sub);
              if (!context.mounted || !promoted) return;
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    content: Text('Promoted "${sub.title}" to a task.'),
                  ),
                );
            },
            onDeleted: (sub, index) {
              final cubit = context.read<TasksCubit>();
              final messenger = ScaffoldMessenger.of(context);
              messenger
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    content: Text('Removed "${sub.title}".'),
                    action: SnackBarAction(
                      label: 'Undo',
                      onPressed: () {
                        final restored = List<SubTask>.of(task.subtasks);
                        final safeIndex = index.clamp(0, restored.length);
                        restored.insert(safeIndex, sub);
                        cubit.updateSubtasks(task, restored);
                      },
                    ),
                  ),
                );
            },
          ),
        ),
        const SizedBox(height: 14),
        GlassContainer(
          enableBlur: false,
          borderRadius: 24,
          blurSigma: 14,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Details',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              _MetadataRow(
                icon: Icons.calendar_today_outlined,
                label: 'Due date',
                value: dueDisplayValue,
                valueColor: isOverdue ? statusColors.overdue : null,
              ),
              const Divider(height: 24),
              _MetadataRow(
                icon: Icons.category_outlined,
                label: 'Category',
                value: task.category.label,
                valueColor: catColor,
              ),
              const Divider(height: 24),
              _MetadataRow(
                icon: Icons.repeat_rounded,
                label: 'Recurrence',
                value: task.recurrence.label,
              ),
              const Divider(height: 24),
              _MetadataRow(
                icon: Icons.notifications_none_rounded,
                label: 'Reminder',
                value: _reminderLabel(task.reminderMinutes),
              ),
              const Divider(height: 24),
              _MetadataRow(
                icon: Icons.update_outlined,
                label: 'Last updated',
                value: _dateTimeFormat.format(task.updatedAt.toLocal()),
              ),
              const Divider(height: 24),
              _MetadataRow(
                icon: task.isSynced
                    ? Icons.cloud_done_outlined
                    : Icons.cloud_upload_outlined,
                label: 'Sync status',
                value: syncLabel,
                valueColor: syncColor,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (!task.isCompleted) ...[
          GlassButton(
            label: 'Start Focus Block',
            icon: Icons.timer_outlined,
            onPressed: () => context.push(
              AppRoutes.focus,
              extra: FocusLaunchArgs(taskId: task.id, taskTitle: task.title),
            ),
          ),
          const SizedBox(height: 10),
        ],
        GlassButton(
          label: 'Edit Task',
          icon: Icons.edit_outlined,
          onPressed: onEdit,
        ),
      ],
    );
  }
}

class _DetailBadge extends StatelessWidget {
  const _DetailBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.34)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      children: [
        Icon(icon, size: 18, color: colorScheme.onSurfaceVariant),
        const SizedBox(width: 10),
        Text(
          label,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const Spacer(),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: valueColor,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _TaskNotFoundView extends StatelessWidget {
  const _TaskNotFoundView({required this.onBackHome});

  final VoidCallback onBackHome;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: GlassContainer(
          borderRadius: 24,
          blurSigma: 14,
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.search_off_rounded,
                size: 52,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 16),
              Text(
                'Task not found',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'This task may have been deleted or does not exist.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              GlassButton(
                label: 'Back to Tasks',
                icon: Icons.arrow_back,
                height: 46,
                onPressed: onBackHome,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
