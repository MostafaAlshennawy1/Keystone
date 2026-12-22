import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/services/backup_service.dart';
import '../../../../core/sync/sync_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/liquid_glass.dart';
import '../../../../core/theme/theme_cubit.dart';
import '../../../auth/presentation/cubit/auth_cubit.dart';
import '../../../auth/presentation/cubit/auth_state.dart';
import '../../domain/entities/task_entity.dart';
import '../cubit/sync_cubit.dart';
import '../cubit/sync_state.dart';
import '../cubit/tasks_cubit.dart';
import '../cubit/tasks_state.dart';
import '../widgets/calendar_agenda_view.dart';
import '../widgets/sync_status_banner.dart';
import '../widgets/task_card.dart';
import '../widgets/task_form_bottom_sheet.dart';
import '../widgets/weekly_insights_card.dart';

/// Main offline-first Liquid Glass tasks dashboard with floating header,
/// KPI progress ring, search & sort, filter pills, swipe gestures, and
/// account/sync sheet.
class TasksHomePage extends StatefulWidget {
  const TasksHomePage({super.key});

  @override
  State<TasksHomePage> createState() => _TasksHomePageState();
}

class _TasksHomePageState extends State<TasksHomePage> {
  final TextEditingController _searchController = TextEditingController();
  final ValueNotifier<String> _searchQuery = ValueNotifier('');
  final ValueNotifier<bool> _isAgendaView = ValueNotifier(false);
  final ValueNotifier<bool> _showInsights = ValueNotifier(true);
  Timer? _searchDebounce;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _searchQuery.dispose();
    _isAgendaView.dispose();
    _showInsights.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    // Debounce so each keystroke doesn't rebuild/filter the whole list.
    _searchDebounce?.cancel();
    if (value.trim().isEmpty) {
      _searchQuery.value = value;
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 150), () {
      if (!mounted) return;
      _searchQuery.value = value;
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    _searchQuery.value = '';
  }

  Future<void> _handleDeleteTask(BuildContext context, TaskEntity task) async {
    final cubit = context.read<TasksCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final deleted = await cubit.deleteTask(task.id);
    if (!mounted || !deleted) return;

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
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

  BackupService get _backupService => sl.isRegistered<BackupService>()
      ? sl<BackupService>()
      : const BackupService();

  Future<void> _openAccountSheet(BuildContext context) async {
    final authCubit = context.read<AuthCubit>();
    final syncCubit = context.read<SyncCubit>();
    final tasksCubit = context.read<TasksCubit>();
    ThemeCubit? themeCubit;
    try {
      themeCubit = context.read<ThemeCubit>();
    } catch (_) {
      themeCubit = null;
    }

    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider<AuthCubit>.value(value: authCubit),
          BlocProvider<SyncCubit>.value(value: syncCubit),
          BlocProvider<TasksCubit>.value(value: tasksCubit),
          if (themeCubit != null)
            BlocProvider<ThemeCubit>.value(value: themeCubit),
        ],
        child: _AccountSyncBottomSheet(backupService: _backupService),
      ),
    );

    if (action == 'import' && context.mounted) {
      await _showImportJsonDialog(context);
    }
  }

  Future<void> _showImportJsonDialog(BuildContext context) async {
    final tasksCubit = context.read<TasksCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final imported = await showDialog<int>(
      context: context,
      builder: (_) => _ImportJsonDialog(
        backupService: _backupService,
        tasksCubit: tasksCubit,
      ),
    );
    if (!mounted || imported == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Imported $imported tasks'),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return LiquidGlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1360),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                    child: _FloatingGlassHeader(
                      onOpenProfile: () => _openAccountSheet(context),
                    ),
                  ),
              BlocSelector<TasksCubit, TasksState, int>(
                selector: (state) =>
                    state is TasksLoaded ? state.pendingCount : 0,
                builder: (context, pendingCount) {
                  return BlocBuilder<SyncCubit, SyncState>(
                    builder: (context, syncState) {
                      return SyncStatusBanner(
                        syncState: syncState,
                        pendingCount: pendingCount,
                        onRetry: () => context.read<SyncCubit>().triggerSync(),
                        onSignIn: () => context.push(AppRoutes.login),
                      );
                    },
                  );
                },
              ),
              ValueListenableBuilder<String>(
                valueListenable: _searchQuery,
                builder: (context, query, _) {
                  return _SearchAndSortRow(
                    searchController: _searchController,
                    searchQuery: query,
                    onSearchChanged: _onSearchChanged,
                    onClearSearch: _clearSearch,
                  );
                },
              ),
              const _FilterPillsBar(),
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
                    if (state is TasksLoaded &&
                        state.actionErrorMessage != null) {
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
                    if (previous.runtimeType != current.runtimeType) {
                      return true;
                    }
                    if (previous is TasksLoaded && current is TasksLoaded) {
                      return previous.allTasks != current.allTasks ||
                          previous.filter != current.filter ||
                          previous.sort != current.sort ||
                          previous.categoryFilter != current.categoryFilter;
                    }
                    if (previous is TasksError && current is TasksError) {
                      return previous.message != current.message;
                    }
                    return false;
                  },
                  builder: (context, state) {
                    if (state is TasksInitial || state is TasksLoading) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (state is TasksError) {
                      return _ErrorView(
                        message: state.message,
                        onRetry: () => context.read<TasksCubit>().loadTasks(),
                      );
                    }

                    final loaded = state as TasksLoaded;
                    
                    return ValueListenableBuilder<bool>(
                      valueListenable: _showInsights,
                      builder: (context, showInsights, _) {
                        return ValueListenableBuilder<String>(
                          valueListenable: _searchQuery,
                          builder: (context, queryStr, _) {
                            final visibleTasks = loaded.searchVisible(queryStr);

                            return ValueListenableBuilder<bool>(
                              valueListenable: _isAgendaView,
                              builder: (context, isAgendaView, _) {
                                return _TasksListView(
                                  allTasks: loaded.allTasks,
                                  tasks: visibleTasks,
                                  activeCount: loaded.activeCount,
                                  completedCount: loaded.completedCount,
                                  overdueCount: loaded.overdueCount,
                                  pendingCount: loaded.pendingCount,
                                  filter: loaded.filter,
                                  categoryFilter: loaded.categoryFilter,
                                  hasAnyTasks: loaded.allTasks.isNotEmpty,
                                  searchQuery: queryStr,
                                  isAgendaView: isAgendaView,
                                  showInsights: showInsights,
                                  onToggleAgenda: (agenda) => _isAgendaView.value = agenda,
                                  onToggleInsights: () => _showInsights.value = !_showInsights.value,
                                  onSelectCategory: (cat) => context.read<TasksCubit>().setCategoryFilter(cat),
                                  onClearSearch: _clearSearch,
                                  onDeleteTask: (task) => _handleDeleteTask(context, task),
                                );
                              },
                            );
                          },
                        );
                      },
                    );
                  },
                ),
              ),
                ],
              ),
            ),
          ),
        ),
        floatingActionButton: GlassButton(
          label: 'New Task',
          icon: Icons.add_rounded,
          height: 50,
          expand: false,
          onPressed: () => TaskFormBottomSheet.show(context),
        ),
      ),
    );
  }
}

class _FloatingGlassHeader extends StatelessWidget {
  const _FloatingGlassHeader({required this.onOpenProfile});

  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return GlassContainer(
      enableBlur: false,
      borderRadius: 22,
      blurSigma: 16,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF3B82F6),
                  Color(0xFF2563EB),
                  Color(0xFF06B6D4),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.35),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(
              Icons.sync_rounded,
              size: 20,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'SyncPulse',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                BlocBuilder<AuthCubit, AuthState>(
                  builder: (context, authState) {
                    final subtitle = authState is AuthAuthenticated
                        ? authState.email
                        : 'Local workspace';
                    return Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          BlocBuilder<SyncCubit, SyncState>(
            builder: (context, syncState) {
              final isSyncing = syncState.status == SyncStatus.syncing;
              return IconButton(
                tooltip: 'Sync now',
                onPressed: isSyncing
                    ? null
                    : () => context.read<SyncCubit>().triggerSync(),
                icon: Icon(
                  Icons.sync,
                  color: isSyncing
                      ? colorScheme.primary
                      : colorScheme.onSurface,
                ),
              );
            },
          ),
          const SizedBox(width: 4),
          BlocBuilder<AuthCubit, AuthState>(
            builder: (context, authState) {
              final initial =
                  authState is AuthAuthenticated &&
                      authState.email.trim().isNotEmpty
                  ? authState.email.trim()[0].toUpperCase()
                  : 'S';
              return Tooltip(
                message: 'Account & Sync',
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: onOpenProfile,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            colorScheme.primary.withValues(
                              alpha: isDark ? 0.45 : 0.25,
                            ),
                            const Color(
                              0xFF06B6D4,
                            ).withValues(alpha: isDark ? 0.40 : 0.22),
                          ],
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(
                            alpha: isDark ? 0.30 : 0.85,
                          ),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          initial,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: isDark ? Colors.white : colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _KpiProgressHeroCard extends StatelessWidget {
  const _KpiProgressHeroCard({
    required this.totalCount,
    required this.completedCount,
    required this.activeCount,
    required this.overdueCount,
    required this.pendingCount,
  });

  final int totalCount;
  final int completedCount;
  final int activeCount;
  final int overdueCount;
  final int pendingCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final statusColors = context.statusColors;
    final progress = totalCount == 0 ? 0.0 : completedCount / totalCount;
    final percent = (progress * 100).round();

    return GlassContainer(
      enableBlur: false,
      borderRadius: 22,
      blurSigma: 14,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          RepaintBoundary(
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: progress),
              duration: const Duration(milliseconds: 450),
              curve: Curves.easeOutCubic,
              builder: (context, animatedValue, _) {
              return SizedBox(
                width: 62,
                height: 62,
                child: CustomPaint(
                  painter: _ProgressRingPainter(
                    progress: animatedValue,
                    trackColor: colorScheme.onSurface.withValues(alpha: 0.12),
                    progressColor: colorScheme.primary,
                    accentColor: const Color(0xFF06B6D4),
                  ),
                  child: Center(
                    child: Text(
                      '$percent%',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              );
              },
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$completedCount of $totalCount completed',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _KpiMicroPill(
                      label: 'Active',
                      count: activeCount,
                      color: colorScheme.primary,
                    ),
                    _KpiMicroPill(
                      label: 'Overdue',
                      count: overdueCount,
                      color: overdueCount > 0
                          ? statusColors.overdue
                          : colorScheme.onSurfaceVariant,
                    ),
                    _KpiMicroPill(
                      label: 'Pending',
                      count: pendingCount,
                      color: pendingCount > 0
                          ? statusColors.pending
                          : colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressRingPainter extends CustomPainter {
  const _ProgressRingPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
    required this.accentColor,
  });

  final double progress;
  final Color trackColor;
  final Color progressColor;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 6.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    final clamped = progress.clamp(0.0, 1.0);
    if (clamped <= 0) return;

    final sweepPaint = Paint()
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: 1.5 * math.pi,
        colors: [progressColor, accentColor, progressColor],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth;

    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * clamped,
      false,
      sweepPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ProgressRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.progressColor != progressColor ||
        oldDelegate.accentColor != accentColor;
  }
}

class _KpiMicroPill extends StatelessWidget {
  const _KpiMicroPill({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Text(
        '$label $count',
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SearchAndSortRow extends StatelessWidget {
  const _SearchAndSortRow({
    required this.searchController,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onClearSearch,
  });

  final TextEditingController searchController;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;

  static String _sortLabel(TaskSort sort) => switch (sort) {
    TaskSort.smart => 'Smart',
    TaskSort.dueDate => 'Due Date',
    TaskSort.priority => 'Priority',
    TaskSort.updatedAt => 'Updated',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: searchController,
              textInputAction: TextInputAction.search,
              onChanged: onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Search tasks...',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                suffixIcon: searchQuery.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: onClearSearch,
                      )
                    : null,
              ),
            ),
          ),
          const SizedBox(width: 8),
          BlocSelector<TasksCubit, TasksState, TaskSort>(
            selector: (state) =>
                state is TasksLoaded ? state.sort : TaskSort.smart,
            builder: (context, activeSort) {
              return PopupMenuButton<TaskSort>(
                tooltip: 'Sort tasks',
                initialValue: activeSort,
                onSelected: (sort) => context.read<TasksCubit>().setSort(sort),
                itemBuilder: (context) => [
                  for (final sort in TaskSort.values)
                    PopupMenuItem<TaskSort>(
                      value: sort,
                      child: Row(
                        children: [
                          Icon(
                            sort == activeSort
                                ? Icons.check_rounded
                                : Icons.sort_rounded,
                            size: 18,
                            color: sort == activeSort
                                ? colorScheme.primary
                                : colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 10),
                          Text(_sortLabel(sort)),
                        ],
                      ),
                    ),
                ],
                child: GlassPill(
                  isSelected: activeSort != TaskSort.smart,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.sort_rounded,
                        size: 17,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _sortLabel(activeSort),
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _FilterPillsBar extends StatelessWidget {
  const _FilterPillsBar();

  static const List<(TaskFilter, String)> _filters = [
    (TaskFilter.all, 'All'),
    (TaskFilter.today, 'Today'),
    (TaskFilter.overdue, 'Overdue'),
    (TaskFilter.active, 'Active'),
    (TaskFilter.completed, 'Completed'),
    (TaskFilter.highPriority, 'High Priority'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return BlocSelector<TasksCubit, TasksState, TaskFilter>(
      selector: (state) => state is TasksLoaded ? state.filter : TaskFilter.all,
      builder: (context, activeFilter) {
        return SizedBox(
          height: 56,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            scrollDirection: Axis.horizontal,
            itemCount: _filters.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final (filter, label) = _filters[index];
              final isSelected = filter == activeFilter;
              return GlassPill(
                isSelected: isSelected,
                onTap: () => context.read<TasksCubit>().setFilter(filter),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                child: Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    color: isSelected
                        ? colorScheme.primary
                        : colorScheme.onSurface,
                  ),
                ),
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
    required this.allTasks,
    required this.tasks,
    required this.activeCount,
    required this.completedCount,
    required this.overdueCount,
    required this.pendingCount,
    required this.filter,
    required this.categoryFilter,
    required this.hasAnyTasks,
    required this.searchQuery,
    required this.isAgendaView,
    required this.showInsights,
    required this.onToggleAgenda,
    required this.onToggleInsights,
    required this.onSelectCategory,
    required this.onClearSearch,
    required this.onDeleteTask,
  });

  final List<TaskEntity> allTasks;
  final List<TaskEntity> tasks;
  final int activeCount;
  final int completedCount;
  final int overdueCount;
  final int pendingCount;
  final TaskFilter filter;
  final TaskCategory? categoryFilter;
  final bool hasAnyTasks;
  final String searchQuery;
  final bool isAgendaView;
  final bool showInsights;
  final ValueChanged<bool> onToggleAgenda;
  final VoidCallback onToggleInsights;
  final ValueChanged<TaskCategory?> onSelectCategory;
  final VoidCallback onClearSearch;
  final ValueChanged<TaskEntity> onDeleteTask;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final totalCount = allTasks.length;

    Widget buildViewTogglePills({bool includeInsightsToggle = true}) {
      return Row(
        children: [
          GlassPill(
            isSelected: !isAgendaView,
            onTap: () => onToggleAgenda(false),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.view_agenda_outlined,
                  size: 16,
                  color: !isAgendaView
                      ? colorScheme.primary
                      : colorScheme.onSurface,
                ),
                const SizedBox(width: 6),
                Text(
                  'List',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: !isAgendaView
                        ? FontWeight.w700
                        : FontWeight.w600,
                    color: !isAgendaView
                        ? colorScheme.primary
                        : colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GlassPill(
            isSelected: isAgendaView,
            onTap: () => onToggleAgenda(true),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.calendar_month_rounded,
                  size: 16,
                  color: isAgendaView
                      ? colorScheme.primary
                      : colorScheme.onSurface,
                ),
                const SizedBox(width: 6),
                Text(
                  'Agenda',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: isAgendaView
                        ? FontWeight.w700
                        : FontWeight.w600,
                    color: isAgendaView
                        ? colorScheme.primary
                        : colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          if (includeInsightsToggle) ...[
            const Spacer(),
            GlassPill(
              isSelected: showInsights,
              onTap: onToggleInsights,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.insights_rounded,
                    size: 16,
                    color: showInsights
                        ? colorScheme.primary
                        : colorScheme.onSurface,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Insights',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: showInsights
                          ? FontWeight.w700
                          : FontWeight.w600,
                      color: showInsights
                          ? colorScheme.primary
                          : colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      );
    }

    Widget buildCategoryPills() {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            GlassPill(
              isSelected: categoryFilter == null,
              onTap: () => onSelectCategory(null),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Text(
                'All Categories',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: categoryFilter == null
                      ? FontWeight.w700
                      : FontWeight.w600,
                  color: categoryFilter == null
                      ? colorScheme.primary
                      : colorScheme.onSurface,
                ),
              ),
            ),
            ...TaskCategory.values.map(
              (cat) => Padding(
                padding: const EdgeInsets.only(left: 8),
                child: GlassPill(
                  isSelected: categoryFilter == cat,
                  onTap: () => onSelectCategory(cat),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  child: Text(
                    cat.label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: categoryFilter == cat
                          ? FontWeight.w700
                          : FontWeight.w600,
                      color: categoryFilter == cat
                          ? colorScheme.primary
                          : colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 980) {
          final pairCount = (tasks.length / 2).ceil();
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 360,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 12, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (allTasks.isNotEmpty) ...[
                        _KpiProgressHeroCard(
                          totalCount: totalCount,
                          completedCount: completedCount,
                          activeCount: activeCount,
                          overdueCount: overdueCount,
                          pendingCount: pendingCount,
                        ),
                        const SizedBox(height: 12),
                      ],
                      buildViewTogglePills(includeInsightsToggle: false),
                      if (allTasks.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        WeeklyInsightsCard(allTasks: allTasks),
                      ],
                    ],
                  ),
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () => context.read<SyncCubit>().triggerSync(),
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 6, 16, 12),
                          child: buildCategoryPills(),
                        ),
                      ),
                      if (isAgendaView)
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(8, 0, 16, 112),
                          sliver: CalendarAgendaView(
                            tasks: tasks,
                            onToggleComplete: (t) => context
                                .read<TasksCubit>()
                                .toggleComplete(t.id),
                            onTapTask: (t) =>
                                context.push(AppRoutes.taskDetails(t.id)),
                            onDeleteTask: onDeleteTask,
                          ),
                        )
                      else if (tasks.isEmpty)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(8, 0, 16, 112),
                            child: _EmptyTasksView(
                              filter: filter,
                              hasAnyTasks: hasAnyTasks,
                              searchQuery: searchQuery,
                              onClearSearch: onClearSearch,
                            ),
                          ),
                        )
                      else
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(8, 0, 16, 112),
                          sliver: SliverList.builder(
                            itemCount: pairCount,
                            itemBuilder: (context, rowIndex) {
                              final leftIndex = rowIndex * 2;
                              final rightIndex = leftIndex + 1;
                              final leftTask = tasks[leftIndex];
                              final rightTask = rightIndex < tasks.length
                                  ? tasks[rightIndex]
                                  : null;

                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: _TaskListRow(
                                      taskId: leftTask.id,
                                      onToggleComplete: () => context
                                          .read<TasksCubit>()
                                          .toggleComplete(leftTask.id),
                                      onTap: () => context.push(
                                        AppRoutes.taskDetails(leftTask.id),
                                      ),
                                      onDelete: () => onDeleteTask(leftTask),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: rightTask == null
                                        ? const SizedBox.shrink()
                                        : _TaskListRow(
                                            taskId: rightTask.id,
                                            onToggleComplete: () => context
                                                .read<TasksCubit>()
                                                .toggleComplete(rightTask.id),
                                            onTap: () => context.push(
                                              AppRoutes.taskDetails(
                                                rightTask.id,
                                              ),
                                            ),
                                            onDelete: () =>
                                                onDeleteTask(rightTask),
                                          ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        }

        return RefreshIndicator(
          onRefresh: () => context.read<SyncCubit>().triggerSync(),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (allTasks.isNotEmpty)
                        _KpiProgressHeroCard(
                          totalCount: totalCount,
                          completedCount: completedCount,
                          activeCount: activeCount,
                          overdueCount: overdueCount,
                          pendingCount: pendingCount,
                        ),
                      buildViewTogglePills(),
                      const SizedBox(height: 10),
                      buildCategoryPills(),
                      if (showInsights && allTasks.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        WeeklyInsightsCard(allTasks: allTasks),
                      ],
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              ),
              if (isAgendaView)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 112),
                  sliver: CalendarAgendaView(
                    tasks: tasks,
                    onToggleComplete: (t) =>
                        context.read<TasksCubit>().toggleComplete(t.id),
                    onTapTask: (t) => context.push(AppRoutes.taskDetails(t.id)),
                    onDeleteTask: onDeleteTask,
                  ),
                )
              else if (tasks.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 112),
                    child: _EmptyTasksView(
                      filter: filter,
                      hasAnyTasks: hasAnyTasks,
                      searchQuery: searchQuery,
                      onClearSearch: onClearSearch,
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 112),
                  sliver: SliverList.builder(
                    itemCount: tasks.length,
                    itemBuilder: (context, index) {
                      final task = tasks[index];
                      return _TaskListRow(
                        taskId: task.id,
                        onToggleComplete: () =>
                            context.read<TasksCubit>().toggleComplete(task.id),
                        onTap: () =>
                            context.push(AppRoutes.taskDetails(task.id)),
                        onDelete: () => onDeleteTask(task),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// One lazy list row. Keeping this as its own widget (with a stable key on the
/// [Dismissible]) lets Flutter reconcile rows by task id instead of rebuilding
/// the entire row subtree whenever the parent list emits.
class _TaskListRow extends StatelessWidget {
  const _TaskListRow({
    required this.taskId,
    required this.onToggleComplete,
    required this.onTap,
    required this.onDelete,
  });

  final String taskId;
  final VoidCallback onToggleComplete;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<TasksCubit, TasksState, TaskEntity?>(
      selector: (state) => state is TasksLoaded ? state.taskById(taskId) : null,
      builder: (context, task) {
        if (task == null) return const SizedBox.shrink();
        final theme = Theme.of(context);
        final statusColors = context.statusColors;

        return Padding(
          key: ValueKey(task.id),
          padding: const EdgeInsets.only(bottom: 10),
          child: Dismissible(
            key: ValueKey('dismiss-${task.id}'),
        direction: DismissDirection.horizontal,
        background: Container(
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: statusColors.synced.withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: statusColors.synced.withValues(alpha: 0.45),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                task.isCompleted
                    ? Icons.undo_rounded
                    : Icons.check_circle_outline_rounded,
                color: statusColors.synced,
              ),
              const SizedBox(width: 8),
              Text(
                task.isCompleted ? 'Reopen' : 'Complete',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: statusColors.synced,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        secondaryBackground: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: theme.colorScheme.errorContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Delete',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onErrorContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.delete_outline_rounded,
                color: theme.colorScheme.onErrorContainer,
              ),
            ],
          ),
        ),
        confirmDismiss: (direction) async {
          if (direction == DismissDirection.startToEnd) {
            HapticFeedback.lightImpact();
            onToggleComplete();
            return false;
          }
          return true;
        },
        onDismissed: (_) => onDelete(),
        child: RepaintBoundary(
          child: TaskCard(
            task: task,
            onToggleComplete: onToggleComplete,
            onTap: onTap,
            onDelete: onDelete,
          ),
        ),
      ),
      );
      },
    );
  }
}

class _AccountSyncBottomSheet extends StatelessWidget {
  const _AccountSyncBottomSheet({required this.backupService});

  static final DateFormat _dateTimeFormat = DateFormat.yMMMd().add_Hm();

  final BackupService backupService;

  Future<void> _handleSignOut(BuildContext context, int pendingCount) async {
    final authCubit = context.read<AuthCubit>();

    if (pendingCount > 0) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          final colorScheme = Theme.of(dialogContext).colorScheme;
          return AlertDialog(
            title: const Text('Pending changes'),
            content: Text(
              'You have $pendingCount unsynced ${pendingCount == 1 ? 'task' : 'tasks'}. '
              'Signing out now may leave those changes unsynced on this device.',
            ),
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
                child: const Text('Sign Out'),
              ),
            ],
          );
        },
      );
      if (confirmed != true || !context.mounted) return;
    }

    Navigator.of(context).pop();
    await authCubit.logout();
  }

  Future<void> _handleExportJson(
    BuildContext context,
    List<TaskEntity> tasks,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final json = await backupService.exportTasksToJson(tasks);
    await Clipboard.setData(ClipboardData(text: json));
    if (!context.mounted) return;
    navigator.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Copied ${tasks.length} tasks as JSON'),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final statusColors = context.statusColors;

    // Narrow selectors: rebuild only when the values this sheet shows
    // actually change, not on every emit from any of the three cubits.
    final email = context.select<AuthCubit, String>(
      (cubit) => cubit.state is AuthAuthenticated
          ? (cubit.state as AuthAuthenticated).email
          : 'Local workspace',
    );
    final isAuthenticated = context.select<AuthCubit, bool>(
      (cubit) => cubit.state is AuthAuthenticated,
    );
    final syncStatus = context.select<SyncCubit, SyncStatus>(
      (cubit) => cubit.state.status,
    );
    final lastSyncedAt = context.select<SyncCubit, DateTime?>(
      (cubit) => cubit.state.lastSyncedAt,
    );
    final pendingCount = context.select<TasksCubit, int>((cubit) {
      final tasksState = cubit.state;
      return tasksState is TasksLoaded ? tasksState.pendingCount : 0;
    });
    ThemeMode? themeMode;
    ThemeCubit? themeCubit;
    try {
      themeMode = context.select<ThemeCubit, ThemeMode>((cubit) => cubit.state);
      themeCubit = context.read<ThemeCubit>();
    } catch (_) {
      themeMode = null;
      themeCubit = null;
    }

    final lastSyncedLabel = lastSyncedAt != null
        ? _dateTimeFormat.format(lastSyncedAt.toLocal())
        : 'Not synced yet';
    final isSyncing = syncStatus == SyncStatus.syncing;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? [
                    const Color(0xFF0F172A).withValues(alpha: 0.94),
                    const Color(0xFF060A17).withValues(alpha: 0.96),
                  ]
                : [
                    Colors.white.withValues(alpha: 0.94),
                    const Color(0xFFEEF4FF).withValues(alpha: 0.96),
                  ],
          ),
          border: Border(
            top: BorderSide(
              color: Colors.white.withValues(alpha: isDark ? 0.24 : 0.90),
            ),
          ),
        ),
        child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.35,
                      ),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: [Color(0xFF3B82F6), Color(0xFF06B6D4)],
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          email.isNotEmpty ? email[0].toUpperCase() : 'S',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Account & Sync',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                GlassContainer(
                  enableBlur: false,
                  borderRadius: 18,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      _SheetStatRow(
                        icon: Icons.schedule_rounded,
                        label: 'Last synced',
                        value: lastSyncedLabel,
                      ),
                      const Divider(height: 20),
                      _SheetStatRow(
                        icon: Icons.cloud_upload_outlined,
                        label: 'Pending tasks',
                        value: '$pendingCount',
                        valueColor: pendingCount > 0
                            ? statusColors.pending
                            : statusColors.synced,
                      ),
                    ],
                  ),
                ),
                if (themeCubit != null) ...[
                  const SizedBox(height: 16),
                  Text('Appearance', style: theme.textTheme.labelLarge),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final option in const [
                        (
                          ThemeMode.system,
                          'System',
                          Icons.brightness_auto_rounded,
                        ),
                        (ThemeMode.light, 'Light', Icons.light_mode_rounded),
                        (ThemeMode.dark, 'Dark', Icons.dark_mode_rounded),
                      ])
                        GlassPill(
                          isSelected: themeMode == option.$1,
                          onTap: () => themeCubit!.setThemeMode(option.$1),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                option.$3,
                                size: 16,
                                color: themeMode == option.$1
                                    ? colorScheme.primary
                                    : colorScheme.onSurface,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                option.$2,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: themeMode == option.$1
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  color: themeMode == option.$1
                                      ? colorScheme.primary
                                      : colorScheme.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                Text('Backup & Restore', style: theme.textTheme.labelLarge),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: GlassPill(
                        onTap: () {
                          final tasksState = context.read<TasksCubit>().state;
                          _handleExportJson(
                            context,
                            tasksState is TasksLoaded
                                ? tasksState.allTasks
                                : const <TaskEntity>[],
                          );
                        },
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.copy_rounded,
                              size: 16,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Export JSON',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GlassPill(
                        onTap: () => Navigator.of(context).pop('import'),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.download_rounded,
                              size: 16,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Import JSON',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                GlassButton(
                  label: 'Sync Now',
                  icon: Icons.sync_rounded,
                  isLoading: isSyncing,
                  onPressed: () => context.read<SyncCubit>().triggerSync(),
                ),
                if (isAuthenticated) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => _handleSignOut(context, pendingCount),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colorScheme.error,
                      side: BorderSide(
                        color: colorScheme.error.withValues(alpha: 0.45),
                      ),
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: const Text('Sign Out'),
                  ),
                ],
              ],
            ),
          ),
        ),
    );
  }
}

class _ImportJsonDialog extends StatefulWidget {
  const _ImportJsonDialog({
    required this.backupService,
    required this.tasksCubit,
  });

  final BackupService backupService;
  final TasksCubit tasksCubit;

  @override
  State<_ImportJsonDialog> createState() => _ImportJsonDialogState();
}

class _ImportJsonDialogState extends State<_ImportJsonDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _errorText;
  bool _isImporting = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    if (_isImporting) return;
    setState(() {
      _isImporting = true;
      _errorText = null;
    });
    try {
      final parsed = await widget.backupService.parseTasksFromJson(_controller.text);
      final imported = await widget.tasksCubit.importTasks(parsed);
      if (!mounted) return;
      Navigator.of(context).pop(imported);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isImporting = false;
        _errorText = 'Invalid JSON backup';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      child: GlassContainer(
        borderRadius: 24,
        blurSigma: 18,
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Import Tasks (JSON)',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              maxLines: 6,
              decoration: InputDecoration(
                hintText: 'Paste exported SyncPulse JSON here...',
                errorText: _errorText,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _isImporting
                      ? null
                      : () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                GlassButton(
                  label: 'Import',
                  height: 44,
                  isLoading: _isImporting,
                  onPressed: _import,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetStatRow extends StatelessWidget {
  const _SheetStatRow({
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
            color: valueColor ?? colorScheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _EmptyTasksView extends StatelessWidget {
  const _EmptyTasksView({
    required this.filter,
    required this.hasAnyTasks,
    required this.searchQuery,
    required this.onClearSearch,
  });

  final TaskFilter filter;
  final bool hasAnyTasks;
  final String searchQuery;
  final VoidCallback onClearSearch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasSearchQuery = searchQuery.trim().isNotEmpty;

    final (icon, title, subtitle) = hasSearchQuery
        ? (
            Icons.search_off_rounded,
            'No matching tasks',
            'No tasks match "${searchQuery.trim()}" in the current view.',
          )
        : !hasAnyTasks
        ? (
            Icons.task_alt_rounded,
            'No tasks yet',
            'Tap New Task to create your first offline-ready task.',
          )
        : switch (filter) {
            TaskFilter.all => (
              Icons.task_alt_rounded,
              'No tasks yet',
              'Tap New Task to create your first offline-ready task.',
            ),
            TaskFilter.today => (
              Icons.today_rounded,
              'Nothing due today',
              'Tasks due today will appear here.',
            ),
            TaskFilter.overdue => (
              Icons.event_available_rounded,
              'No overdue tasks',
              'You are caught up on all scheduled deadlines.',
            ),
            TaskFilter.active => (
              Icons.done_all_rounded,
              'All caught up',
              'There are no active tasks remaining.',
            ),
            TaskFilter.completed => (
              Icons.check_circle_outline_rounded,
              'No completed tasks',
              'Check off a task to see it here.',
            ),
            TaskFilter.highPriority => (
              Icons.flag_outlined,
              'No high-priority tasks',
              'Tasks marked High priority will appear here.',
            ),
          };

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: GlassContainer(
          borderRadius: 24,
          blurSigma: 14,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 52,
                color: colorScheme.primary.withValues(alpha: 0.78),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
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
              if (hasSearchQuery) ...[
                const SizedBox(height: 16),
                GlassPill(
                  isSelected: true,
                  onTap: onClearSearch,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.clear_rounded,
                        size: 16,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Clear search',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: GlassContainer(
          borderRadius: 24,
          blurSigma: 14,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 48,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 14),
              Text(
                'Unable to load tasks',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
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
              GlassButton(
                label: 'Retry',
                icon: Icons.refresh,
                height: 44,
                onPressed: onRetry,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
