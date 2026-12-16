import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../auth/presentation/cubit/auth_cubit.dart';
import '../../domain/entities/task_entity.dart';
import '../cubit/sync_cubit.dart';
import '../cubit/sync_state.dart';
import '../cubit/tasks_cubit.dart';
import '../cubit/tasks_state.dart';
import '../widgets/sync_status_banner.dart';
import '../widgets/task_card.dart';
import '../widgets/task_form_bottom_sheet.dart';

/// Main offline-first tasks dashboard with sync status, filter chips,
/// pull-to-refresh, and task creation/management actions.
class TasksHomePage extends StatelessWidget {
  const TasksHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SyncPulse'),
        actions: [
          IconButton(
            tooltip: 'Sync now',
            icon: const Icon(Icons.sync),
            onPressed: () => context.read<SyncCubit>().triggerSync(),
          ),
          IconButton(
            tooltip: 'Log out',
            icon: const Icon(Icons.logout),
            onPressed: () => context.read<AuthCubit>().logout(),
          ),
        ],
      ),
      body: Column(
        children: [
          BlocBuilder<SyncCubit, SyncState>(
            builder: (context, syncState) {
              return SyncStatusBanner(
                syncState: syncState,
                onRetry: () => context.read<SyncCubit>().triggerSync(),
              );
            },
          ),
          const _FilterChipsBar(),
          Expanded(
            child: BlocConsumer<TasksCubit, TasksState>(
              listenWhen: (previous, current) {
                if (current is! TasksLoaded ||
                    current.actionErrorMessage == null) {
                  return false;
                }
                if (previous is TasksLoaded) {
                  return previous.actionErrorMessage !=
                      current.actionErrorMessage;
                }
                return true;
              },
              listener: (context, state) {
                if (state is TasksLoaded && state.actionErrorMessage != null) {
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
              },
              buildWhen: (previous, current) {
                if (previous.runtimeType != current.runtimeType) return true;
                if (previous is TasksLoaded && current is TasksLoaded) {
                  return previous.allTasks != current.allTasks ||
                      previous.filter != current.filter;
                }
                if (previous is TasksError && current is TasksError) {
                  return previous.message != current.message;
                }
                return false;
              },
              builder: (context, state) {
                return switch (state) {
                  TasksInitial() || TasksLoading() => const Center(
                    child: CircularProgressIndicator(),
                  ),
                  TasksError(:final message) => _ErrorView(
                    message: message,
                    onRetry: () => context.read<TasksCubit>().loadTasks(),
                  ),
                  TasksLoaded() => _TasksListView(
                    tasks: state.filteredTasks,
                    filter: state.filter,
                    hasAnyTasks: state.allTasks.isNotEmpty,
                  ),
                };
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'New Task',
        onPressed: () => TaskFormBottomSheet.show(context),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _FilterChipsBar extends StatelessWidget {
  const _FilterChipsBar();

  static const List<(TaskFilter, String)> _filters = [
    (TaskFilter.all, 'All'),
    (TaskFilter.active, 'Active'),
    (TaskFilter.completed, 'Completed'),
    (TaskFilter.highPriority, 'High Priority'),
  ];

  @override
  Widget build(BuildContext context) {
    return BlocSelector<TasksCubit, TasksState, TaskFilter>(
      selector: (state) => state is TasksLoaded ? state.filter : TaskFilter.all,
      builder: (context, activeFilter) {
        return SizedBox(
          height: 56,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            scrollDirection: Axis.horizontal,
            itemCount: _filters.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final (filter, label) = _filters[index];
              final isSelected = filter == activeFilter;
              return ChoiceChip(
                label: Text(label),
                selected: isSelected,
                onSelected: (_) {
                  context.read<TasksCubit>().setFilter(filter);
                },
              );
            },
          ),
        );
      },
    );
  }
}

class _TasksListView extends StatelessWidget {
  const _TasksListView({
    required this.tasks,
    required this.filter,
    required this.hasAnyTasks,
  });

  final List<TaskEntity> tasks;
  final TaskFilter filter;
  final bool hasAnyTasks;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () => context.read<SyncCubit>().triggerSync(),
      child: tasks.isEmpty
          ? LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: _EmptyTasksView(
                      filter: filter,
                      hasAnyTasks: hasAnyTasks,
                    ),
                  ),
                );
              },
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
              itemCount: tasks.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final task = tasks[index];
                return TaskCard(
                  task: task,
                  onToggleComplete: () =>
                      context.read<TasksCubit>().toggleComplete(task.id),
                  onTap: () => context.push(AppRoutes.taskDetails(task.id)),
                  onDelete: () =>
                      context.read<TasksCubit>().deleteTask(task.id),
                );
              },
            ),
    );
  }
}

class _EmptyTasksView extends StatelessWidget {
  const _EmptyTasksView({
    required this.filter,
    required this.hasAnyTasks,
  });

  final TaskFilter filter;
  final bool hasAnyTasks;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final (title, subtitle) = !hasAnyTasks
        ? ('No tasks yet', 'Tap + to create your first offline-ready task.')
        : switch (filter) {
            TaskFilter.all => (
              'No tasks yet',
              'Tap + to create your first offline-ready task.',
            ),
            TaskFilter.active => (
              'All caught up',
              'There are no active tasks remaining.',
            ),
            TaskFilter.completed => (
              'No completed tasks',
              'Check off a task to see it here.',
            ),
            TaskFilter.highPriority => (
              'No high-priority tasks',
              'Tasks marked High priority will appear here.',
            ),
          };

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.task_alt_rounded,
              size: 56,
              color: colorScheme.primary.withValues(alpha: 0.65),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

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
              Icons.error_outline_rounded,
              size: 52,
              color: theme.colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(
              'Unable to load tasks',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
