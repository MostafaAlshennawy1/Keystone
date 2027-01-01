import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/local_database.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/lifecycle/day_rollover_controller.dart';
import '../../../../core/lifecycle/web_visibility_listener.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/services/backup_coordinator.dart';
import '../../../../core/services/backup_file_io.dart';
import '../../../../core/services/backup_service.dart';
import '../../../../core/services/backup_v3_service.dart';
import '../../../../core/services/home_widget_service.dart';
import '../../../../core/services/pwa_install_service.dart';
import '../../../../core/sync/sync_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/liquid_glass.dart';
import '../../../../core/theme/theme_cubit.dart';
import '../../../../core/time/clock.dart';
import '../../../auth/presentation/cubit/auth_cubit.dart';
import '../../../auth/presentation/cubit/auth_state.dart';
import '../../../auth/presentation/widgets/sign_out_confirm_dialog.dart';
import '../../../focus/presentation/cubit/focus_cubit.dart';
import '../../../focus/presentation/cubit/focus_state.dart';
import '../../../focus/presentation/focus_launch_args.dart';
import '../../../focus/presentation/widgets/focus_running_bar.dart';
import '../../../habits/data/habit_repository.dart';
import '../../../habits/domain/habit_entities.dart';
import '../../../habits/presentation/widgets/habits_strip.dart';
import '../../../plan/data/daily_plan_repository.dart';
import '../../../plan/domain/plan_generator.dart';
import '../../../plan/presentation/cubit/daily_plan_cubit.dart';
import '../../../plan/presentation/widgets/daily_plan_section.dart';
import '../../../progress/domain/progress_rules.dart';
import '../../../progress/presentation/widgets/streak_history_sheet.dart';
import '../../../review/presentation/pages/evening_review_sheet.dart';
import '../../../settings/presentation/widgets/optional_modules_sheet.dart';
import '../../../unlocks/presentation/cubit/unlocks_cubit.dart';
import '../../../unlocks/presentation/cubit/unlocks_state.dart';
import '../../domain/entities/task_entity.dart';
import '../cubit/sync_cubit.dart';
import '../cubit/sync_state.dart';
import '../cubit/tasks_cubit.dart';
import '../cubit/tasks_state.dart';
import '../widgets/backup_restore_sheet.dart';
import '../widgets/day_timeline_view.dart';
import '../widgets/quick_capture_sheet.dart';
import '../widgets/quick_reschedule_sheet.dart';
import '../widgets/sync_status_banner.dart';
import '../widgets/sync_summary_sheet.dart';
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

class _TasksHomePageState extends State<TasksHomePage>
    with WidgetsBindingObserver {
  final TextEditingController _searchController = TextEditingController();
  final ValueNotifier<String> _searchQuery = ValueNotifier('');
  final ValueNotifier<bool> _isAgendaView = ValueNotifier(false);
  final ValueNotifier<bool> _showInsights = ValueNotifier(true);
  Timer? _searchDebounce;
  int _weekStartDay = DateTime.monday;
  String? _loadedPlanDay;
  late final DayRolloverController _dayRolloverController;
  WebVisibilityHandle? _webVisibilityHandle;
  StreamSubscription<Set<String>>? _companionSyncSub;
  List<HabitEntity> _habits = const [];
  Set<String> _completedHabitIds = const {};

  Future<void> _loadHabits() async {
    if (!sl.isRegistered<HabitRepository>()) return;
    final repo = sl<HabitRepository>();
    final today = HabitRepository.formatLocalDay(DateTime.now());
    final all = await repo.getActiveHabits();
    final scheduled = all.where((h) => h.isScheduledFor(DateTime.now())).toList();
    final done = await repo.getCompletedHabitIdsForDay(today);
    if (!mounted) return;
    setState(() {
      _habits = scheduled;
      _completedHabitIds = done;
    });
  }

  Future<void> _toggleHabit(String habitId) async {
    if (!sl.isRegistered<HabitRepository>()) return;
    final today = HabitRepository.formatLocalDay(DateTime.now());
    await sl<HabitRepository>().toggleHabitForDay(habitId, today);
    await _loadHabits();
    if (mounted) context.read<SyncCubit>().scheduleCompanionSync();
  }

  void _openQuickCapture() {
    QuickCaptureSheet.show(
      context,
      onSubmit: (parsed) {
        unawaited(
          context.read<TasksCubit>().createTask(
            title: parsed.title,
            priority: parsed.priority,
            category: parsed.category,
            dueDate: parsed.dueDate,
            estimatedMinutes: parsed.estimatedMinutes,
          ),
        );
      },
    );
  }

  void _openEveningReview(List<TaskEntity> allTasks) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final tomorrow = todayStart.add(const Duration(days: 1));
    final stragglers = allTasks
        .where(
          (t) =>
              !t.isDeleted &&
              !t.isCompleted &&
              t.dueDate != null &&
              t.dueDate!.toLocal().isBefore(tomorrow),
        )
        .toList();
    final openTasks =
        allTasks.where((t) => !t.isDeleted && !t.isCompleted).toList();
    final unlocksState = context.read<UnlocksCubit>().state;
    final focusState = context.read<FocusCubit>().state;
    final todayFocus = focusState is FocusRunning
        ? focusState.todayFocusedMinutes
        : (focusState is FocusIdle ? focusState.todayFocusedMinutes : 0);
    final todayKey = HabitRepository.formatLocalDay(now);
    var todayPoints = 0;
    var streak = 0;
    if (unlocksState is UnlocksLoaded) {
      streak = unlocksState.summary.currentStreak;
      for (final d in unlocksState.summary.days) {
        if (d.day == todayKey) todayPoints = d.points;
      }
    }
    final tasksCubit = context.read<TasksCubit>();
    EveningReviewSheet.show(
      context,
      stragglers: stragglers,
      openTasks: openTasks,
      todayFocusMinutes: todayFocus,
      currentStreak: streak,
      todayPoints: todayPoints,
      onMarkDone: (id) => unawaited(tasksCubit.toggleComplete(id)),
      onMoveToTomorrow: (id) {
        final match = allTasks.where((t) => t.id == id).firstOrNull;
        if (match == null) return;
        unawaited(
          tasksCubit.updateTask(
            match.copyWith(
              dueDate: tomorrow,
              updatedAt: DateTime.now().toUtc(),
            ),
          ),
        );
      },
      onPickTomorrowBig3: (picked) async {
        if (!sl.isRegistered<DailyPlanRepository>()) return;
        final tmrKey = HabitRepository.formatLocalDay(tomorrow);
        final slots = [
          for (var i = 0; i < picked.length && i < 3; i++)
            PlanSlotItem(
              slotIndex: i,
              taskId: picked[i].id,
              title: picked[i].title,
              source: 'manual',
              isDone: false,
            ),
        ];
        await sl<DailyPlanRepository>().savePlan(tmrKey, slots);
        if (mounted) context.read<SyncCubit>().scheduleCompanionSync();
      },
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final clock = sl.isRegistered<Clock>() ? sl<Clock>() : const SystemClock();
    _dayRolloverController = DayRolloverController(
      clock: clock,
      onDayChanged: _handleDayRollover,
    )..start();
    _webVisibilityHandle = attachWebVisibilityListener(_handleAppResumed);
    _loadWeekStartDay();
    unawaited(_loadHabits());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _subscribeToCompanionSync();
      HomeWidgetService.pendingNewTaskNotifier.addListener(
        _consumePendingNewTaskSheet,
      );
      _consumePendingNewTaskSheet();
      try {
        final tasksState = context.read<TasksCubit>().state;
        if (tasksState is TasksLoaded) {
          _triggerDailyPlanLoadIfNeeded(tasksState.allTasks);
        }
      } catch (_) {}
    });
  }

  void _consumePendingNewTaskSheet() {
    if (!mounted || !HomeWidgetService.pendingNewTaskNotifier.value) return;
    HomeWidgetService.pendingNewTaskNotifier.value = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _openQuickCapture();
      }
    });
  }

  void _subscribeToCompanionSync() {
    if (_companionSyncSub != null) return;
    SyncCubit? syncCubit;
    try {
      syncCubit = context.read<SyncCubit>();
    } catch (_) {
      return;
    }
    _companionSyncSub = syncCubit.onCompanionTablesUpdated.listen((tables) {
      if (!mounted) return;
      if (tables.contains('focus_sessions')) {
        try {
          unawaited(
            context.read<FocusCubit>().syncActiveSessionFromRepository(),
          );
        } catch (_) {}
      } else if (tables.contains('daily_stats')) {
        try {
          unawaited(context.read<FocusCubit>().refreshTodayMinutes());
        } catch (_) {}
      }
      if (tables.contains('daily_plan')) {
        try {
          final tasksState = context.read<TasksCubit>().state;
          final tasks = tasksState is TasksLoaded
              ? tasksState.allTasks
              : const <TaskEntity>[];
          unawaited(
            context
                .read<DailyPlanCubit>()
                .reloadForToday(tasks, allowGenerate: false),
          );
        } catch (_) {}
      }
      if (tables.contains('unlocks') || tables.contains('streak_freezes')) {
        try {
          unawaited(context.read<UnlocksCubit>().load());
        } catch (_) {}
      }
    });
  }

  void _handleDayRollover() {
    if (!mounted) return;
    unawaited(_loadHabits());
    setState(() {
      _loadedPlanDay = null;
    });
    try {
      unawaited(context.read<FocusCubit>().refreshTodayMinutes());
    } catch (_) {}
    try {
      final tasksState = context.read<TasksCubit>().state;
      if (tasksState is TasksLoaded) {
        _triggerDailyPlanLoadIfNeeded(tasksState.allTasks);
      }
    } catch (_) {}
    try {
      unawaited(context.read<UnlocksCubit>().load());
    } catch (_) {}
  }

  void _handleAppResumed() {
    if (!mounted) return;
    _loadWeekStartDay();
    if (_dayRolloverController.checkAndRollOver()) {
      // _handleDayRollover already ran via callback.
    }
    try {
      unawaited(context.read<SyncCubit>().syncIncremental(throttle: true));
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _handleAppResumed();
    }
  }

  Future<void> _loadWeekStartDay() async {
    if (!sl.isRegistered<LocalDatabase>()) return;
    try {
      final raw = await sl<LocalDatabase>().getSetting('settings.week_start');
      final parsed = int.tryParse(raw ?? '');
      final next = (parsed != null && parsed >= 1 && parsed <= 7)
          ? parsed
          : DateTime.monday;
      if (!mounted || next == _weekStartDay) return;
      setState(() => _weekStartDay = next);
    } catch (_) {
      // Safe no-op in widget tests without an initialized database.
    }
  }

  void _triggerDailyPlanLoadIfNeeded(List<TaskEntity> allTasks) {
    final todayKey = _dayRolloverController.currentDayKey;
    if (_loadedPlanDay == todayKey) return;
    DailyPlanCubit? planCubit;
    try {
      planCubit = context.read<DailyPlanCubit>();
    } catch (_) {
      planCubit = null;
    }
    if (planCubit == null) return;
    _loadedPlanDay = todayKey;
    planCubit.loadForToday(allTasks);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _dayRolloverController.dispose();
    _webVisibilityHandle?.dispose();
    _companionSyncSub?.cancel();
    HomeWidgetService.pendingNewTaskNotifier.removeListener(
      _consumePendingNewTaskSheet,
    );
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
    } else if (action == 'settings' && context.mounted) {
      await context.push(AppRoutes.settings);
      if (mounted) {
        await _loadWeekStartDay();
      }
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
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
                child: _FloatingGlassHeader(
                  onOpenProfile: () => _openAccountSheet(context),
                ),
              ),
              BlocSelector<TasksCubit, TasksState, int>(
                selector: (state) =>
                    state is TasksLoaded ? state.pendingCount : 0,
                builder: (context, pendingCount) {
                  // Item 40: hide Sign In button while already authenticated so
                  // tapping it never bounces back from the router guard.
                  final isAuthenticated = context.select<AuthCubit, bool>(
                    (cubit) => cubit.state is AuthAuthenticated,
                  );
                  return BlocBuilder<SyncCubit, SyncState>(
                    builder: (context, syncState) {
                      return SyncStatusBanner(
                        syncState: syncState,
                        pendingCount: pendingCount,
                        onRetry: () => context.read<SyncCubit>().triggerSync(),
                        onSignIn: isAuthenticated
                            ? null
                            : () => context.push(AppRoutes.login),
                      );
                    },
                  );
                },
              ),
              Expanded(
                child: MultiBlocListener(
                  listeners: [
                    // Item 28: keep home points/rating/streak live when a task
                    // is completed or a focus block ends.
                    BlocListener<TasksCubit, TasksState>(
                      listenWhen: (previous, current) =>
                          previous is TasksLoaded &&
                          current is TasksLoaded &&
                          previous.completedCount != current.completedCount,
                      listener: (context, _) {
                        if (sl.isRegistered<UnlocksCubit>()) {
                          unawaited(sl<UnlocksCubit>().load());
                        }
                      },
                    ),
                    BlocListener<FocusCubit, FocusState>(
                      listenWhen: (previous, current) =>
                          previous is FocusRunning && current is FocusIdle,
                      listener: (context, _) {
                        if (sl.isRegistered<UnlocksCubit>()) {
                          unawaited(sl<UnlocksCubit>().load());
                        }
                      },
                    ),
                  ],
                  child: BlocListener<TasksCubit, TasksState>(
                    listenWhen: (previous, current) =>
                        _loadedPlanDay != _dayRolloverController.currentDayKey &&
                        current is TasksLoaded,
                    listener: (context, state) {
                      if (state is TasksLoaded) {
                        _triggerDailyPlanLoadIfNeeded(state.allTasks);
                      }
                    },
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
                                  searchController: _searchController,
                                  searchQuery: queryStr,
                                  onSearchChanged: _onSearchChanged,
                                  isAgendaView: isAgendaView,
                                  showInsights: showInsights,
                                  onToggleAgenda: (agenda) => _isAgendaView.value = agenda,
                                  onToggleInsights: () => _showInsights.value = !_showInsights.value,
                                  onSelectCategory: (cat) => context.read<TasksCubit>().setCategoryFilter(cat),
                                  onClearSearch: _clearSearch,
                                  onDeleteTask: (task) => _handleDeleteTask(context, task),
                                  weekStartDay: _weekStartDay,
                                  habits: _habits,
                                  completedHabitIds: _completedHabitIds,
                                  onToggleHabit: _toggleHabit,
                                  onManageHabits: () {
                                    if (!sl.isRegistered<HabitRepository>()) return;
                                    showManageHabitsSheet(
                                      context,
                                      repository: sl<HabitRepository>(),
                                      onChanged: () {
                                        unawaited(_loadHabits());
                                        if (mounted) {
                                          context
                                              .read<SyncCubit>()
                                              .scheduleCompanionSync();
                                        }
                                      },
                                    );
                                  },
                                  onOpenQuickCapture: _openQuickCapture,
                                  onOpenEveningReview: () =>
                                      _openEveningReview(loaded.allTasks),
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
    final isDark = theme.brightness == Brightness.dark;
    final mutedColor =
        isDark ? const Color(0xFF8E8C88) : const Color(0xFF6B6760);
    final boneColor =
        isDark ? const Color(0xFFF2EFE9) : const Color(0xFF171614);
    final surface2 =
        isDark ? const Color(0xFF1A1A1D) : const Color(0xFFE7E2D8);
    final pillText =
        isDark ? const Color(0xFFC8C4BC) : const Color(0xFF4A4742);

    final dateLabel =
        DateFormat('EEEE d MMM').format(DateTime.now()).toUpperCase();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                dateLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.w500,
                  color: mutedColor,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Today',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.8,
                  height: 1.1,
                  color: boneColor,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Builder(
            builder: (context) {
              UnlocksCubit? unlocksCubit;
              try {
                unlocksCubit = context.read<UnlocksCubit>();
              } catch (_) {
                unlocksCubit = null;
              }

              Widget buildBadges(Set<String> activeUnlocks, int currentStreak) {
                final hasFrame = activeUnlocks.contains('badge.frame');
                final hasAccent = activeUnlocks.contains('widget.accent');
                final hasStreakWidget = activeUnlocks.contains('widget.streak');
                final accentColor = isDark
                    ? const Color(0xFFE5A93B)
                    : const Color(0xFFB7791F);
                final defaultBorder = isDark
                    ? const Color(0xFF28282C)
                    : const Color(0xFFDAD4C9);

                final rankPill = Material(
                  color: surface2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                    side: BorderSide(
                      color: hasAccent ? accentColor : defaultBorder,
                      width: 1,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    hoverColor: boneColor.withValues(alpha: 0.06),
                    onTap: () {
                      context.push(AppRoutes.unlocks);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Text(
                        'Rank',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: hasAccent ? accentColor : pillText,
                        ),
                      ),
                    ),
                  ),
                );

                final framedRank = hasFrame
                    ? Container(
                        key: const Key('badge_frame_home'),
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: hasAccent
                                ? accentColor.withValues(alpha: 0.65)
                                : boneColor.withValues(alpha: 0.45),
                            width: 1,
                          ),
                        ),
                        child: rankPill,
                      )
                    : rankPill;

                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (hasStreakWidget) ...[
                      Container(
                        key: const Key('streak_widget_home'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: surface2,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: hasAccent ? accentColor : defaultBorder,
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.local_fire_department_rounded,
                              size: 13,
                              color: hasAccent ? accentColor : boneColor,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              '${currentStreak}d',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: pillText,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    framedRank,
                    const SizedBox(width: 8),
                    Tooltip(
                      message: 'Account & Settings',
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: onOpenProfile,
                          borderRadius: BorderRadius.circular(999),
                          hoverColor: boneColor.withValues(alpha: 0.08),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: surface2,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: defaultBorder,
                                width: 1,
                              ),
                            ),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (var i = 0; i < 3; i++) ...[
                                    Container(
                                      width: 3.5,
                                      height: 3.5,
                                      decoration: BoxDecoration(
                                        color: boneColor.withValues(
                                          alpha: 0.85,
                                        ),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    if (i < 2) const SizedBox(height: 3),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              }

              if (unlocksCubit == null) {
                return buildBadges(const <String>{}, 0);
              }
              return BlocBuilder<UnlocksCubit, UnlocksState>(
                builder: (context, unlocksState) {
                  if (unlocksState is UnlocksLoaded) {
                    return buildBadges(
                      unlocksState.activeUnlockIds,
                      unlocksState.summary.currentStreak,
                    );
                  }
                  return buildBadges(const <String>{}, 0);
                },
              );
            },
          ),
        ),
      ],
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
    final isDark = theme.brightness == Brightness.dark;
    final mutedColor =
        isDark ? const Color(0xFF8E8C88) : const Color(0xFF6B6760);
    final boneColor =
        isDark ? const Color(0xFFF2EFE9) : const Color(0xFF171614);
    final trackColor =
        isDark ? const Color(0xFF232326) : const Color(0xFFDDD7CC);
    final emberColor =
        isDark ? const Color(0xFFF2EFE9) : const Color(0xFF171614);

    const dailyGoalMinutes = 300; // 5h daily goal

    UnlocksCubit? unlocksCubit;
    try {
      unlocksCubit = context.read<UnlocksCubit>();
    } catch (_) {
      unlocksCubit = null;
    }

    Widget buildHero(int focusedMinutes, Set<String> activeUnlocks) {
      final hasRing = activeUnlocks.contains('widget.ring');
      final hasAccent = activeUnlocks.contains('widget.accent');
      final accentColor = hasAccent
          ? (isDark ? const Color(0xFFE5A93B) : const Color(0xFFB7791F))
          : emberColor;

      final hours = focusedMinutes ~/ 60;
      final mins = focusedMinutes % 60;
      final formattedTime = '${hours}h ${mins.toString().padLeft(2, '0')}m';
      final focusProgress = (focusedMinutes / dailyGoalMinutes).clamp(0.0, 1.0);
      final focusPercent = (focusProgress * 100).round();

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'FOCUSED TODAY',
                      style: TextStyle(
                        fontSize: 12,
                        letterSpacing: 1.92,
                        fontWeight: FontWeight.w500,
                        color: mutedColor,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          formattedTime,
                          style: TextStyle(
                            fontSize: 36,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.9,
                            height: 1.05,
                            color: boneColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '/ 5h',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: mutedColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (hasRing)
                SizedBox(
                  key: const Key('progress_ring_widget'),
                  width: 48,
                  height: 48,
                  child: CustomPaint(
                    painter: _ProgressRingPainter(
                      progress: focusProgress,
                      trackColor: trackColor,
                      progressColor: accentColor,
                      accentColor: accentColor,
                    ),
                    child: Center(
                      child: Text(
                        '$focusPercent%',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: hasAccent ? accentColor : mutedColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                )
              else
                Container(
                  key: const Key('progress_percent_plain'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: trackColor.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$focusPercent%',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: hasAccent ? accentColor : mutedColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 4,
              child: LinearProgressIndicator(
                value: focusProgress,
                backgroundColor: trackColor,
                valueColor: AlwaysStoppedAnimation<Color>(accentColor),
              ),
            ),
          ),
        ],
      );
    }

    Widget wrapWithUnlocks(int focusedMinutes) {
      if (unlocksCubit == null) {
        return buildHero(focusedMinutes, const <String>{});
      }
      return BlocBuilder<UnlocksCubit, UnlocksState>(
        builder: (context, unlocksState) {
          final active = unlocksState is UnlocksLoaded
              ? unlocksState.activeUnlockIds
              : const <String>{};
          return buildHero(focusedMinutes, active);
        },
      );
    }

    FocusCubit? focusCubit;
    try {
      focusCubit = context.read<FocusCubit>();
    } catch (_) {
      focusCubit = null;
    }
    if (focusCubit == null) {
      return wrapWithUnlocks(0);
    }

    return BlocBuilder<FocusCubit, FocusState>(
      builder: (context, state) {
        final mins = state.todayFocusedSeconds ~/ 60;
        return wrapWithUnlocks(mins);
      },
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
    const strokeWidth = 3.5;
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
      ..color = progressColor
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

class _StartBlockButton extends StatelessWidget {
  const _StartBlockButton();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FocusCubit, FocusState>(
      builder: (context, state) {
        if (state is FocusRunning) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: () => context.push(AppRoutes.focus),
              child: FocusRunningBar(
                state: state,
                onFinish: () => context.read<FocusCubit>().finishBlock(),
                onAbandon: () => context.read<FocusCubit>().abandonBlock(),
              ),
            ),
          );
        }

        final selectedMinutes =
            state is FocusIdle ? state.selectedMinutes : 50;

        final isDark = Theme.of(context).brightness == Brightness.dark;
        final btnBg =
            isDark ? const Color(0xFFF2EFE9) : const Color(0xFF171614);
        final btnFg =
            isDark ? const Color(0xFF0D0D0E) : const Color(0xFFF6F3EE);

        final borderColor =
            isDark ? const Color(0xFF2E2E33) : const Color(0xFFC5BEB2);
        final fgColor =
            isDark ? const Color(0xFFF2EFE9) : const Color(0xFF171614);

        return Row(
          children: [
            Expanded(
              child: Material(
                color: btnBg,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => context.push(AppRoutes.focus),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Center(
                      child: Text(
                        'Start focus · ${selectedMinutes}m',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.35,
                          color: btnFg,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Item 26: start a contest block directly from Home in 2 taps.
            OutlinedButton(
              onPressed: () => context.push(
                AppRoutes.focus,
                extra: const FocusLaunchArgs(
                  initialMinutes: 120,
                  kind: 'contest',
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: fgColor,
                side: BorderSide(color: borderColor),
                minimumSize: const Size(84, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text(
                'Contest',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StatsTrioRow extends StatelessWidget {
  const _StatsTrioRow({required this.allTasks});

  final List<TaskEntity> allTasks;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final dividerColor =
        isDark ? const Color(0xFF1E1E21) : const Color(0xFFE5E0D6);
    final mutedColor =
        isDark ? const Color(0xFF8E8C88) : const Color(0xFF6B6760);
    final boneColor =
        isDark ? const Color(0xFFF2EFE9) : const Color(0xFF171614);
    Widget statCell(String label, String value, {String? unit}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              letterSpacing: 1.68,
              color: mutedColor,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: boneColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (unit != null) ...[
                const SizedBox(width: 4),
                Text(
                  unit,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: mutedColor,
                  ),
                ),
              ],
            ],
          ),
        ],
      );
    }

    ProgressSummary computeFallbackSummary() {
      final now = DateTime.now();
      String fmtDay(DateTime d) =>
          '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

      final tasksByDay = <String, int>{};
      for (final task in allTasks) {
        if (!task.isCompleted || task.isDeleted) continue;
        final local = (task.completedAt ?? task.updatedAt).toLocal();
        final key = fmtDay(local);
        tasksByDay[key] = (tasksByDay[key] ?? 0) + 1;
      }

      return ProgressRules.compute(
        today: fmtDay(now),
        activities: [
          for (final entry in tasksByDay.entries)
            DailyActivityInput(day: entry.key, tasksDone: entry.value),
        ],
      );
    }

    UnlocksCubit? unlocksCubit;
    try {
      unlocksCubit = context.read<UnlocksCubit>();
    } catch (_) {
      unlocksCubit = null;
    }

    final Widget content;
    if (unlocksCubit != null) {
      content = BlocBuilder<UnlocksCubit, UnlocksState>(
        builder: (context, unlocksState) {
          final summary = unlocksState is UnlocksLoaded
              ? unlocksState.summary
              : computeFallbackSummary();
          return InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => StreakHistorySheet.show(context, summary: summary),
            child: Row(
              children: [
                Expanded(
                  child: statCell(
                    'STREAK',
                    '${summary.currentStreak}',
                    unit: 'd',
                  ),
                ),
                Expanded(child: statCell('POINTS', '${summary.totalPoints}')),
                Expanded(child: statCell('RATING', '${summary.currentRating}')),
              ],
            ),
          );
        },
      );
    } else {
      final summary = computeFallbackSummary();
      content = InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => StreakHistorySheet.show(context, summary: summary),
        child: Row(
          children: [
            Expanded(
              child: statCell('STREAK', '${summary.currentStreak}', unit: 'd'),
            ),
            Expanded(child: statCell('POINTS', '${summary.totalPoints}')),
            Expanded(child: statCell('RATING', '${summary.currentRating}')),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.only(top: 14),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: dividerColor, width: 1)),
      ),
      child: content,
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
    required this.searchController,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.isAgendaView,
    required this.showInsights,
    required this.onToggleAgenda,
    required this.onToggleInsights,
    required this.onSelectCategory,
    required this.onClearSearch,
    required this.onDeleteTask,
    required this.weekStartDay,
    required this.habits,
    required this.completedHabitIds,
    required this.onToggleHabit,
    required this.onManageHabits,
    required this.onOpenQuickCapture,
    required this.onOpenEveningReview,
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
  final TextEditingController searchController;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final bool isAgendaView;
  final bool showInsights;
  final ValueChanged<bool> onToggleAgenda;
  final VoidCallback onToggleInsights;
  final ValueChanged<TaskCategory?> onSelectCategory;
  final VoidCallback onClearSearch;
  final ValueChanged<TaskEntity> onDeleteTask;
  final int weekStartDay;
  final List<HabitEntity> habits;
  final Set<String> completedHabitIds;
  final ValueChanged<String> onToggleHabit;
  final VoidCallback onManageHabits;
  final VoidCallback onOpenQuickCapture;
  final VoidCallback onOpenEveningReview;

  Widget _buildWeeklyReviewCard(
    BuildContext context,
    List<TaskEntity> allTasks,
    bool initiallyExpanded,
  ) {
    UnlocksCubit? unlocksCubit;
    try {
      unlocksCubit = context.read<UnlocksCubit>();
    } catch (_) {
      unlocksCubit = null;
    }
    if (unlocksCubit == null) {
      return WeeklyInsightsCard(
        allTasks: allTasks,
        initiallyExpanded: initiallyExpanded,
        weekStartDay: weekStartDay,
      );
    }
    return BlocBuilder<UnlocksCubit, UnlocksState>(
      builder: (context, unlocksState) {
        final focusByDay = <String, int>{};
        if (unlocksState is UnlocksLoaded) {
          for (final day in unlocksState.summary.days) {
            if (day.focusMinutes > 0) {
              focusByDay[day.day] = day.focusMinutes;
            }
          }
        }
        return WeeklyInsightsCard(
          allTasks: allTasks,
          dailyFocusMinutes: focusByDay,
          initiallyExpanded: initiallyExpanded,
          weekStartDay: weekStartDay,
        );
      },
    );
  }

  Widget _buildPlanSection(BuildContext context, List<TaskEntity> allTasks) {
    DailyPlanCubit? planCubit;
    try {
      planCubit = context.read<DailyPlanCubit>();
    } catch (_) {
      planCubit = null;
    }
    if (planCubit == null) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DailyPlanSection(
          allTasks: allTasks,
          onToggleTaskComplete: (taskId) {
            context.read<TasksCubit>().toggleComplete(taskId);
          },
          onOpenTask: (taskId) => context.push(AppRoutes.taskDetails(taskId)),
          onCreateTask: () => TaskFormBottomSheet.show(context),
        ),
        const SizedBox(height: 16),
        HabitsStrip(
          habits: habits,
          completedIds: completedHabitIds,
          onToggle: onToggleHabit,
          onManage: onManageHabits,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onOpenQuickCapture,
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                icon: const Icon(Icons.bolt_rounded, size: 17),
                label: const Text('Quick Capture'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onOpenEveningReview,
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                icon: const Icon(Icons.bedtime_outlined, size: 17),
                label: const Text('Wrap-Up'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTasksHeader(BuildContext context, int totalCount) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mutedColor =
        isDark ? const Color(0xFF8E8C88) : const Color(0xFF6B6760);
    final dimColor =
        isDark ? const Color(0xFF5E5D59) : const Color(0xFF8E8A82);
    final surfaceColor =
        isDark ? const Color(0xFF141416) : const Color(0xFFECE8E0);
    final boneColor =
        isDark ? const Color(0xFFF2EFE9) : const Color(0xFF171614);
    final focusBorder =
        isDark ? const Color(0xFF2E2E33) : const Color(0xFFC5BEB2);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'TASKS',
                style: TextStyle(
                  fontSize: 12,
                  letterSpacing: 1.92,
                  fontWeight: FontWeight.w500,
                  color: mutedColor,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => onToggleAgenda(!isAgendaView),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isAgendaView
                                ? Icons.view_list_rounded
                                : Icons.schedule_rounded,
                            size: 14,
                            color: boneColor,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isAgendaView ? 'List' : 'Timeline',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: boneColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$completedCount of $totalCount',
                    style: TextStyle(
                      fontSize: 12,
                      color: mutedColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        TextField(
          controller: searchController,
          textInputAction: TextInputAction.search,
          onChanged: onSearchChanged,
          style: TextStyle(fontSize: 12, color: boneColor),
          decoration: InputDecoration(
            hintText: 'Search tasks…',
            hintStyle: TextStyle(fontSize: 12, color: dimColor),
            filled: true,
            fillColor: surfaceColor,
            isDense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: focusBorder, width: 1),
            ),
            suffixIcon: searchQuery.isNotEmpty
                ? IconButton(
                    tooltip: 'Clear search',
                    icon: Icon(Icons.close_rounded, size: 16, color: mutedColor),
                    onPressed: onClearSearch,
                  )
                : null,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalCount = allTasks.length;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 980) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 380,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 16, 16, 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _KpiProgressHeroCard(
                        totalCount: totalCount,
                        completedCount: completedCount,
                        activeCount: activeCount,
                        overdueCount: overdueCount,
                        pendingCount: pendingCount,
                      ),
                      const SizedBox(height: 24),
                      const _StartBlockButton(),
                      const SizedBox(height: 24),
                      _StatsTrioRow(allTasks: allTasks),
                      const SizedBox(height: 24),
                      _buildWeeklyReviewCard(context, allTasks, true),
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
                          padding: const EdgeInsets.fromLTRB(16, 16, 24, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildPlanSection(context, allTasks),
                              const SizedBox(height: 24),
                              _buildTasksHeader(context, totalCount),
                              const SizedBox(height: 4),
                            ],
                          ),
                        ),
                      ),
                      if (isAgendaView)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 24, 112),
                            child: DayTimelineView(
                              tasks: allTasks,
                              selectedDay: DateTime.now(),
                              onTapTask: (task) => context
                                  .push(AppRoutes.taskDetails(task.id)),
                              onToggleTask: (task) => context
                                  .read<TasksCubit>()
                                  .toggleComplete(task.id),
                              onQuickReschedule: (task) =>
                                  QuickRescheduleSheet.show(
                                context,
                                task: task,
                                onReschedule: (newDue) => context
                                    .read<TasksCubit>()
                                    .rescheduleTask(task.id, newDue),
                              ),
                              onFixConflict: (task, newDue) => context
                                  .read<TasksCubit>()
                                  .rescheduleTask(task.id, newDue),
                            ),
                          ),
                        )
                      else if (tasks.isEmpty)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 24, 112),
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
                          padding: const EdgeInsets.fromLTRB(16, 0, 24, 112),
                          sliver: SliverList.builder(
                            itemCount: tasks.length,
                            itemBuilder: (context, index) {
                              final task = tasks[index];
                              return _TaskListRow(
                                taskId: task.id,
                                onToggleComplete: () => context
                                    .read<TasksCubit>()
                                    .toggleComplete(task.id),
                                onTap: () => context
                                    .push(AppRoutes.taskDetails(task.id)),
                                onDelete: () => onDeleteTask(task),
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
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _KpiProgressHeroCard(
                        totalCount: totalCount,
                        completedCount: completedCount,
                        activeCount: activeCount,
                        overdueCount: overdueCount,
                        pendingCount: pendingCount,
                      ),
                      const SizedBox(height: 24),
                      const _StartBlockButton(),
                      const SizedBox(height: 24),
                      _buildPlanSection(context, allTasks),
                      const SizedBox(height: 24),
                      _buildTasksHeader(context, totalCount),
                      const SizedBox(height: 4),
                    ],
                  ),
                ),
              ),
              if (isAgendaView)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                    child: DayTimelineView(
                      tasks: allTasks,
                      selectedDay: DateTime.now(),
                      onTapTask: (task) =>
                          context.push(AppRoutes.taskDetails(task.id)),
                      onToggleTask: (task) =>
                          context.read<TasksCubit>().toggleComplete(task.id),
                      onQuickReschedule: (task) => QuickRescheduleSheet.show(
                        context,
                        task: task,
                        onReschedule: (newDue) => context
                            .read<TasksCubit>()
                            .rescheduleTask(task.id, newDue),
                      ),
                      onFixConflict: (task, newDue) => context
                          .read<TasksCubit>()
                          .rescheduleTask(task.id, newDue),
                    ),
                  ),
                )
              else if (tasks.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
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
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 0),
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
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 112),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _StatsTrioRow(allTasks: allTasks),
                      const SizedBox(height: 24),
                      _buildWeeklyReviewCard(context, allTasks, false),
                    ],
                  ),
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

        return Dismissible(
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

    final signedOut = await confirmAndSignOut(context, authCubit);
    if (signedOut && context.mounted) {
      Navigator.of(context).pop();
    }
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
          color: isDark ? const Color(0xFF141416) : const Color(0xFFFFFFFF),
          border: Border(
            top: BorderSide(
              color: isDark
                  ? const Color(0xFF26262A)
                  : const Color(0xFFE2DDD3),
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
                        color: isDark
                            ? const Color(0xFFF2EFE9)
                            : const Color(0xFF171614),
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.12)
                              : Colors.black.withValues(alpha: 0.12),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          email.isNotEmpty ? email[0].toUpperCase() : 'K',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: isDark
                                ? const Color(0xFF0D0D0E)
                                : const Color(0xFFF6F3EE),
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
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(
                        Icons.close_rounded,
                        color: colorScheme.onSurfaceVariant,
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
                if (kIsWeb && PwaInstallService.shouldShowInstallButton) ...[
                  const SizedBox(height: 16),
                  Material(
                    color: isDark
                        ? const Color(0xFF1A1A1D)
                        : const Color(0xFFF3EFE8),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () async {
                        if (PwaInstallService.canPromptInstall) {
                          final installed =
                              await PwaInstallService.promptInstall();
                          if (installed && context.mounted) {
                            Navigator.of(context).pop();
                          }
                          return;
                        }
                        if (!context.mounted) return;
                        final message = PwaInstallService.isIosSafari
                            ? 'Tap the Share button (↑) at the bottom of Safari, then choose "Add to Home Screen".'
                            : 'Open your browser menu (⋮ or ⋯) and choose "Install app" or "Add to Home Screen".';
                        await showDialog<void>(
                          context: context,
                          builder: (dialogCtx) => AlertDialog(
                            title: const Text('Install Keystone'),
                            content: Text(message),
                            actions: [
                              FilledButton(
                                onPressed: () =>
                                    Navigator.of(dialogCtx).pop(),
                                child: const Text('Got it'),
                              ),
                            ],
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.install_mobile_rounded,
                              size: 18,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Install App Shortcut',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    PwaInstallService.isIosSafari
                                        ? 'Add Keystone to your iPhone Home Screen'
                                        : 'Install Keystone for quick offline access',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: isDark
                                          ? const Color(0xFFA3A09B)
                                          : colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Material(
                  color: isDark
                      ? const Color(0xFF1A1A1D)
                      : const Color(0xFFF3EFE8),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      Navigator.of(context).pop('settings');
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.tune_rounded,
                            size: 18,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'All Settings',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'Notifications, quiet hours, week start & account',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: isDark
                                        ? const Color(0xFFA3A09B)
                                        : colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Material(
                  color: isDark
                      ? const Color(0xFF1A1A1D)
                      : const Color(0xFFF3EFE8),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      Navigator.of(context).pop();
                      context.push(AppRoutes.focusHistory);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.history_toggle_off_rounded,
                            size: 18,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Focus Session History',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text('Optional Modules', style: theme.textTheme.labelLarge),
                const SizedBox(height: 8),
                Material(
                  color: isDark
                      ? const Color(0xFF1A1A1D)
                      : const Color(0xFFF3EFE8),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () async {
                      final db = sl.isRegistered<LocalDatabase>()
                          ? sl<LocalDatabase>()
                          : null;
                      final saved = await db?.getSetting(
                        OptionalModulesSheet.codeforcesEnabledKey,
                      );
                      var enabled = saved == 'true';
                      if (!context.mounted) return;
                      await showModalBottomSheet<void>(
                        context: context,
                        backgroundColor: Colors.transparent,
                        builder: (sheetCtx) => StatefulBuilder(
                          builder: (ctx, setSheetState) => OptionalModulesSheet(
                            isCodeforcesEnabled: enabled,
                            onToggleCodeforces: (next) async {
                              setSheetState(() => enabled = next);
                              await db?.setSetting(
                                OptionalModulesSheet.codeforcesEnabledKey,
                                next ? 'true' : 'false',
                              );
                            },
                            onOpenCodeforces: () {
                              Navigator.of(sheetCtx).pop();
                              context.push(AppRoutes.codeforces);
                            },
                          ),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.extension_outlined,
                            size: 18,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Codeforces & Add-ons',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'Off by default · Toggle optional modules',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: isDark
                                        ? const Color(0xFFA3A09B)
                                        : colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text('Backup & Restore', style: theme.textTheme.labelLarge),
                const SizedBox(height: 8),
                Material(
                  color: isDark
                      ? const Color(0xFF1A1A1D)
                      : const Color(0xFFF3EFE8),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () async {
                      final coordinator = sl.isRegistered<BackupCoordinator>()
                          ? sl<BackupCoordinator>()
                          : BackupCoordinator(
                              localDatabase: sl<LocalDatabase>(),
                            );
                      final tasksCubit = context.read<TasksCubit>();
                      FocusCubit? focusCubit;
                      DailyPlanCubit? planCubit;
                      UnlocksCubit? unlocksCubit;
                      try {
                        focusCubit = context.read<FocusCubit>();
                      } catch (_) {}
                      try {
                        planCubit = context.read<DailyPlanCubit>();
                      } catch (_) {}
                      try {
                        unlocksCubit = context.read<UnlocksCubit>();
                      } catch (_) {}

                      await BackupRestoreSheet.show(
                        context,
                        onSaveBackup: () async {
                          final json = await coordinator.exportAllToJson();
                          final now = DateTime.now();
                          final stamp =
                              '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
                          return saveBackupJsonFile(
                            fileName: 'keystone-backup-$stamp.json',
                            content: json,
                          );
                        },
                        onRestoreBackup: (replaceMode) async {
                          final raw = await pickBackupJsonFile();
                          if (raw == null || raw.trim().isEmpty) return null;
                          final result = await coordinator.restoreFromJson(
                            raw,
                            mode: replaceMode
                                ? ImportMode.replace
                                : ImportMode.merge,
                          );
                          await tasksCubit.loadTasks();
                          if (focusCubit != null) await focusCubit.load();
                          if (planCubit != null &&
                              tasksCubit.state is TasksLoaded) {
                            await planCubit.loadForToday(
                              (tasksCubit.state as TasksLoaded).allTasks,
                            );
                          }
                          if (unlocksCubit != null) await unlocksCubit.load();
                          return 'Restored ${result.totalRestored} items (${result.tasks} tasks, ${result.focusSessions} focus blocks, ${result.dailyPlan} plan slots, ${result.unlocks} unlocks).';
                        },
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.save_alt_rounded,
                            size: 18,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Save or Restore File (.json)',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'Tasks, focus, plan, stats, unlocks & add-ons',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: isDark
                                        ? const Color(0xFFA3A09B)
                                        : colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Material(
                  color: isDark
                      ? const Color(0xFF1A1A1D)
                      : const Color(0xFFF3EFE8),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () async {
                      final syncCubit = context.read<SyncCubit>();
                      final summary = await syncCubit.loadLastSummary();
                      if (!context.mounted) return;
                      await SyncSummarySheet.show(
                        context,
                        lastSyncedLabel: summary == null
                            ? null
                            : DateFormat.yMMMd()
                                .add_Hm()
                                .format(summary.completedAt.toLocal()),
                        summaryText: summary?.toPlainWords() ??
                            'No sync report recorded yet.',
                        rows: [
                          if (summary != null)
                            for (final o in summary.outcomes)
                              (
                                label: o.label,
                                pushed: o.pushed,
                                pulled: o.pulled,
                                error: o.error,
                              ),
                        ],
                        onSyncNow: () => syncCubit.triggerSync(),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.history_rounded,
                            size: 18,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'View Last Sync Summary',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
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
                hintText: 'Paste exported Keystone JSON here...',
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
