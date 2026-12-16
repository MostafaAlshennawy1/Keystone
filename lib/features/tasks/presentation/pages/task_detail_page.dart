import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/routing/app_router.dart';
import '../../domain/entities/task_entity.dart';
import '../cubit/tasks_cubit.dart';
import '../cubit/tasks_state.dart';
import '../widgets/task_form_bottom_sheet.dart';

/// Displays full details for a single task and supports cold-start deep links
/// (`/tasks/:id`) by fetching directly via [TasksCubit.getTaskById].
class TaskDetailPage extends StatefulWidget {
  const TaskDetailPage({
    super.key,
    required this.taskId,
  });

  final String taskId;

  @override
  State<TaskDetailPage> createState() => _TaskDetailPageState();
}

class _TaskDetailPageState extends State<TaskDetailPage> {
  TaskEntity? _task;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadTask();
  }

  Future<void> _loadTask() async {
    final fetched = await context.read<TasksCubit>().getTaskById(widget.taskId);
    if (!mounted) return;
    setState(() {
      _task = fetched;
      _isLoading = false;
    });
  }

  Future<void> _deleteTask(TaskEntity task) async {
    await context.read<TasksCubit>().deleteTask(task.id);
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.home);
    }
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

    TaskEntity? matched;
    for (final item in state.allTasks) {
      if (item.id == widget.taskId) {
        matched = item;
        break;
      }
    }

    if (matched != _task || _isLoading) {
      setState(() {
        _task = matched;
        _isLoading = false;
      });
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
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Task Details'),
          actions: task == null
              ? null
              : [
                  IconButton(
                    tooltip: 'Edit task',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () =>
                        TaskFormBottomSheet.show(context, initialTask: task),
                  ),
                  IconButton(
                    tooltip: 'Delete task',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _deleteTask(task),
                  ),
                ],
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : task == null
                ? _TaskNotFoundView(
                    onBackHome: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go(AppRoutes.home);
                      }
                    },
                  )
                : _TaskDetailContent(
                    task: task,
                    onToggleComplete: () =>
                        context.read<TasksCubit>().toggleComplete(task.id),
                    onEdit: () =>
                        TaskFormBottomSheet.show(context, initialTask: task),
                  ),
      ),
    );
  }
}

class _TaskDetailContent extends StatelessWidget {
  const _TaskDetailContent({
    required this.task,
    required this.onToggleComplete,
    required this.onEdit,
  });

  final TaskEntity task;
  final VoidCallback onToggleComplete;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final description = task.description?.trim();
    final hasDescription = description != null && description.isNotEmpty;
    final dueDate = task.dueDate;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: SwitchListTile(
            value: task.isCompleted,
            onChanged: (_) => onToggleComplete(),
            title: Text(
              task.isCompleted ? 'Completed' : 'Active',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              task.isCompleted
                  ? 'Tap to mark this task as active'
                  : 'Tap to mark this task as completed',
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    decoration:
                        task.isCompleted ? TextDecoration.lineThrough : null,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _DetailBadge(
                      icon: Icons.flag_outlined,
                      label: switch (task.priority) {
                        TaskPriority.low => 'Low Priority',
                        TaskPriority.medium => 'Medium Priority',
                        TaskPriority.high => 'High Priority',
                      },
                      color: switch (task.priority) {
                        TaskPriority.low => Colors.teal,
                        TaskPriority.medium => Colors.orange,
                        TaskPriority.high => Colors.red,
                      },
                    ),
                    _DetailBadge(
                      icon: task.isSynced
                          ? Icons.cloud_done_outlined
                          : Icons.cloud_upload_outlined,
                      label: task.isSynced ? 'Synced' : 'Pending sync',
                      color: task.isSynced ? Colors.green : Colors.amber.shade800,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  'Description',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  hasDescription ? description : 'No description provided.',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: hasDescription
                        ? colorScheme.onSurface
                        : colorScheme.onSurfaceVariant,
                    fontStyle:
                        hasDescription ? FontStyle.normal : FontStyle.italic,
                  ),
                ),
                const Divider(height: 32),
                _MetadataRow(
                  icon: Icons.calendar_today_outlined,
                  label: 'Due date',
                  value: dueDate != null
                      ? DateFormat.yMMMd().format(dueDate.toLocal())
                      : 'None',
                ),
                const SizedBox(height: 12),
                _MetadataRow(
                  icon: Icons.update_outlined,
                  label: 'Last updated',
                  value: DateFormat.yMMMd().add_Hm().format(
                    task.updatedAt.toLocal(),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: onEdit,
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Edit Task'),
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
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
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
  });

  final IconData icon;
  final String label;
  final String value;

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
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 56,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'Task not found',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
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
            FilledButton.tonalIcon(
              onPressed: onBackHome,
              icon: const Icon(Icons.arrow_back),
              label: const Text('Back to Tasks'),
            ),
          ],
        ),
      ),
    );
  }
}
