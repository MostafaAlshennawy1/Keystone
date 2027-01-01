import 'dart:async';

import 'package:flutter/foundation.dart'
    show kIsWeb, debugPrint, PlatformDispatcher;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'core/database/local_database.dart';
import 'core/di/injection_container.dart';
import 'core/presentation/schema_downgrade_screen.dart';
import 'core/routing/app_router.dart';
import 'core/services/auth_deep_link_service.dart';
import 'core/services/home_widget_service.dart';
import 'core/services/notification_service.dart';
import 'core/sound/keystone_sound_service.dart';
import 'core/sync/companion_table_sync_service.dart';
import 'core/sync/sync_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_cubit.dart';
import 'features/auth/presentation/cubit/auth_cubit.dart';
import 'features/auth/presentation/cubit/auth_state.dart';
import 'features/focus/presentation/cubit/focus_cubit.dart';
import 'features/focus/presentation/focus_launch_args.dart';
import 'features/plan/presentation/cubit/daily_plan_cubit.dart';
import 'features/tasks/presentation/cubit/sync_cubit.dart';
import 'features/tasks/presentation/cubit/tasks_cubit.dart';
import 'features/unlocks/presentation/cubit/unlocks_cubit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    // Cap image cache on Web/iOS Safari PWA to stay safely under memory limits.
    PaintingBinding.instance.imageCache.maximumSizeBytes = 40 << 20;
  }

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Unhandled platform error: $error\n$stack');
    return true;
  };

  await initDependencies();

  // Avoid holding back the first frame for 99.9% of launches: run initial
  // deep-link check after first frame (safe on Android & Web).
  final deepLinks = sl<AuthDeepLinkService>();

  runApp(const KeystoneApp());

  WidgetsBinding.instance.addPostFrameCallback((_) {
    // Sequence initial deep-link handling BEFORE reading pendingErrorMessage
    // or starting warm-link listener so cold-start auth errors are never dropped.
    unawaited(
      _safeRun('deep links', () async {
        try {
          await deepLinks
              .handleInitialLink()
              .timeout(const Duration(seconds: 3));
        } finally {
          deepLinks.init();
          final pendingError = deepLinks.pendingErrorMessage;
          if (pendingError != null) {
            deepLinks.pendingErrorMessage = null;
            sl<AuthCubit>().handleAuthRedirectError(pendingError);
          }
        }
      }),
    );
    if (!kIsWeb) {
      unawaited(
        _safeRun('notifications', () => sl<NotificationService>().init()),
      );
      if (sl.isRegistered<HomeWidgetService>()) {
        unawaited(
          _safeRun(
            'widget routes',
            () => sl<HomeWidgetService>().initRouteListener((target) {
              _KeystoneAppState.handleOrBufferWidgetTarget(target);
            }),
          ),
        );
      }
    }
  });
}

/// Runs a fire-and-forget startup task without letting one failure escape or
/// prevent the other post-frame tasks from running.
Future<void> _safeRun(String label, Future<void> Function() action) async {
  try {
    await action();
  } catch (error, stack) {
    debugPrint('$label startup task failed: $error\n$stack');
  }
}

/// Root application widget wiring global Cubits, Material 3 themes, and GoRouter.
class KeystoneApp extends StatefulWidget {
  const KeystoneApp({super.key});

  @override
  State<KeystoneApp> createState() => _KeystoneAppState();
}

class _KeystoneAppState extends State<KeystoneApp> {
  static WidgetLaunchTarget? _pendingWidgetTarget;

  static void handleOrBufferWidgetTarget(WidgetLaunchTarget target) {
    if (!sl.isRegistered<AuthCubit>() ||
        sl<AuthCubit>().state is! AuthAuthenticated) {
      _pendingWidgetTarget = target;
      return;
    }
    _navigateToWidgetTarget(target);
  }

  static void _navigateToWidgetTarget(WidgetLaunchTarget target) {
    final router = sl<AppRouter>().router;
    if (target.route.startsWith('/focus')) {
      final args = target.focusMinutes != null
          ? FocusLaunchArgs(initialMinutes: target.focusMinutes)
          : null;
      router.go(AppRoutes.focus, extra: args);
    } else if (target.route.startsWith('/unlocks')) {
      router.go(AppRoutes.unlocks);
    } else {
      router.go(AppRoutes.home);
      if (target.opensNewTaskSheet) {
        HomeWidgetService.pendingNewTaskNotifier.value = true;
      }
    }
  }

  Timer? _wave1Timer;
  Timer? _wave2Timer;
  StreamSubscription<SyncCompletionEvent>? _syncWidgetSub;
  StreamSubscription<Set<String>>? _companionWidgetSub;

  void _cancelHydrationTimers() {
    _wave1Timer?.cancel();
    _wave1Timer = null;
    _wave2Timer?.cancel();
    _wave2Timer = null;
    _syncWidgetSub?.cancel();
    _syncWidgetSub = null;
    _companionWidgetSub?.cancel();
    _companionWidgetSub = null;
  }

  @override
  void dispose() {
    _cancelHydrationTimers();
    super.dispose();
  }

  void _hydrateAuthenticated(BuildContext context) {
    _cancelHydrationTimers();
    final focusCubit = context.read<FocusCubit>();
    final dailyPlanCubit = context.read<DailyPlanCubit>();
    final unlocksCubit = context.read<UnlocksCubit>();
    final syncCubit = context.read<SyncCubit>();
    final themeCubit = context.read<ThemeCubit>();
    final tasksCubit = context.read<TasksCubit>();

    if (sl.isRegistered<LocalDatabase>()) {
      focusCubit.attachDatabase(sl<LocalDatabase>());
    }
    void onMutationWithWidget() {
      syncCubit.scheduleCompanionSync();
      if (!kIsWeb && sl.isRegistered<HomeWidgetService>()) {
        sl<HomeWidgetService>().scheduleUpdate();
      }
    }

    focusCubit.setOnLocalMutation(onMutationWithWidget);
    dailyPlanCubit.setOnLocalMutation(onMutationWithWidget);
    unlocksCubit.setOnLocalMutation(onMutationWithWidget);
    if (sl.isRegistered<KeystoneSoundService>()) {
      focusCubit.setOnPauseOrEndSound(() {
        final snd = sl<KeystoneSoundService>();
        if (snd.autoStopOnPause) {
          snd.stopAmbient();
        }
      });
    }

    if (!kIsWeb && sl.isRegistered<HomeWidgetService>()) {
      final widgets = sl<HomeWidgetService>();
      widgets.scheduleUpdate();
      if (sl.isRegistered<SyncService>()) {
        _syncWidgetSub = sl<SyncService>().onSyncCompleted.listen((event) {
          if (event.hasRemoteChanges) widgets.scheduleUpdate();
        });
      }
      if (sl.isRegistered<CompanionTableSyncService>()) {
        _companionWidgetSub = sl<CompanionTableSyncService>().onTablesUpdated
            .listen((_) => widgets.scheduleUpdate());
      }
    }

    // Wave 0 — Critical for first interactive Home frame.
    unawaited(themeCubit.loadTheme(resetIfUnset: true));
    unawaited(tasksCubit.loadTasks());
    unawaited(
      _safeRun('onboarding', () => sl<AppRouter>().refreshOnboardingFlag()),
    );

    final pendingTarget = _pendingWidgetTarget;
    if (pendingTarget != null) {
      _pendingWidgetTarget = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && sl<AuthCubit>().state is AuthAuthenticated) {
          _navigateToWidgetTarget(pendingTarget);
        }
      });
    }

    // Wave 1 — Post-paint focus & today plan hydration.
    _wave1Timer = Timer(const Duration(milliseconds: 250), () async {
      if (!mounted || sl<AuthCubit>().state is! AuthAuthenticated) return;
      await focusCubit.load();
    });

    // Wave 2 — Idle background work (unlocks stats, network sync, nudges).
    _wave2Timer = Timer(const Duration(milliseconds: 900), () async {
      if (!mounted || sl<AuthCubit>().state is! AuthAuthenticated) return;
      await unlocksCubit.load();
      if (!mounted || sl<AuthCubit>().state is! AuthAuthenticated) return;
      await syncCubit.init();
      if (!kIsWeb && mounted && sl<AuthCubit>().state is AuthAuthenticated) {
        await _safeRun(
          'nudges',
          () => sl<NotificationService>().rescheduleDailyNudgesFromSettings(),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isAuthenticated = sl<AuthCubit>().state is AuthAuthenticated;
    final focusCubit = sl<FocusCubit>();
    if (sl.isRegistered<LocalDatabase>()) {
      focusCubit.attachDatabase(sl<LocalDatabase>());
    }
    return MultiBlocProvider(
      providers: [
        BlocProvider<ThemeCubit>(
          create: (_) {
            final cubit = sl<ThemeCubit>();
            if (isAuthenticated) {
              cubit.loadTheme(resetIfUnset: true);
            }
            return cubit;
          },
        ),
        BlocProvider<AuthCubit>.value(
          value: sl<AuthCubit>()..checkAuthStatus(),
        ),
        BlocProvider<TasksCubit>(
          create: (_) {
            final cubit = sl<TasksCubit>();
            if (isAuthenticated) {
              cubit.loadTasks();
            }
            return cubit;
          },
        ),
        BlocProvider<FocusCubit>.value(
          value: isAuthenticated ? (focusCubit..load()) : focusCubit,
        ),
        BlocProvider<DailyPlanCubit>.value(
          value: sl<DailyPlanCubit>(),
        ),
        BlocProvider<UnlocksCubit>.value(
          value: isAuthenticated
              ? (sl<UnlocksCubit>()..load())
              : sl<UnlocksCubit>(),
        ),
        BlocProvider<SyncCubit>(
          create: (_) {
            final cubit = sl<SyncCubit>();
            if (isAuthenticated) {
              cubit.init();
            }
            return cubit;
          },
        ),
      ],
      child: BlocListener<AuthCubit, AuthState>(
        listenWhen: (prev, curr) {
          if (prev.runtimeType != curr.runtimeType) return true;
          if (prev is AuthAuthenticated && curr is AuthAuthenticated) {
            return prev.email != curr.email;
          }
          return false;
        },
        listener: (context, state) {
          if (state is AuthAuthenticated) {
            _hydrateAuthenticated(context);
          } else if (state is AuthUnauthenticated) {
            _cancelHydrationTimers();
            unawaited(context.read<SyncCubit>().reset());
            context.read<TasksCubit>().reset();
            context.read<FocusCubit>().reset();
            context.read<DailyPlanCubit>().reset();
            context.read<UnlocksCubit>().reset();
          }
        },
        child: BlocBuilder<ThemeCubit, ThemeMode>(
          builder: (context, themeMode) {
            final localDb = sl.isRegistered<LocalDatabase>()
                ? sl<LocalDatabase>()
                : null;
            return MaterialApp.router(
              title: 'Keystone',
              // showPerformanceOverlay: true,
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: themeMode,
              routerConfig: sl<AppRouter>().router,
              builder: (context, child) {
                final clampedMedia = MediaQuery.of(context).copyWith(
                  textScaler: MediaQuery.textScalerOf(context).clamp(
                    minScaleFactor: 1.0,
                    maxScaleFactor: 1.3,
                  ),
                );
                Widget content = child ?? const SizedBox.shrink();
                if (localDb != null) {
                  content = ValueListenableBuilder<
                    DatabaseSchemaDowngradeException?
                  >(
                    valueListenable: localDb.schemaDowngradeNotifier,
                    builder: (ctx, downgradeError, routerChild) {
                      if (downgradeError == null) {
                        return routerChild ?? const SizedBox.shrink();
                      }
                      return SchemaDowngradeScreen(
                        error: downgradeError,
                        onStartFresh: () async {
                          await sl<SyncCubit>().reset();
                          await localDb.backupAndResetCurrentDatabase();
                          if (sl<AuthCubit>().state is AuthAuthenticated &&
                              ctx.mounted) {
                            _hydrateAuthenticated(ctx);
                          }
                        },
                      );
                    },
                    child: content,
                  );
                }
                return MediaQuery(data: clampedMedia, child: content);
              },
            );
          },
        ),
      ),
    );
  }
}
