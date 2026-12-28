import 'dart:async';

import 'package:flutter/foundation.dart'
    show kIsWeb, debugPrint, PlatformDispatcher;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'core/database/local_database.dart';
import 'core/di/injection_container.dart';
import 'core/routing/app_router.dart';
import 'core/services/auth_deep_link_service.dart';
import 'core/services/notification_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_cubit.dart';
import 'features/auth/presentation/cubit/auth_cubit.dart';
import 'features/auth/presentation/cubit/auth_state.dart';
import 'features/focus/presentation/cubit/focus_cubit.dart';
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
class KeystoneApp extends StatelessWidget {
  const KeystoneApp({super.key});

  static void _hydrateAuthenticated(BuildContext context) {
    final focusCubit = context.read<FocusCubit>();
    final dailyPlanCubit = context.read<DailyPlanCubit>();
    final unlocksCubit = context.read<UnlocksCubit>();
    final syncCubit = context.read<SyncCubit>();
    final themeCubit = context.read<ThemeCubit>();
    final tasksCubit = context.read<TasksCubit>();

    if (sl.isRegistered<LocalDatabase>()) {
      focusCubit.attachDatabase(sl<LocalDatabase>());
    }
    focusCubit.setOnLocalMutation(syncCubit.scheduleCompanionSync);
    dailyPlanCubit.setOnLocalMutation(syncCubit.scheduleCompanionSync);
    unlocksCubit.setOnLocalMutation(syncCubit.scheduleCompanionSync);

    // Wave 0 — Critical for first interactive Home frame.
    unawaited(themeCubit.loadTheme(resetIfUnset: true));
    unawaited(tasksCubit.loadTasks());
    unawaited(
      _safeRun('onboarding', () => sl<AppRouter>().refreshOnboardingFlag()),
    );

    // Wave 1 — Post-paint focus & today plan hydration.
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 250), () async {
        if (sl<AuthCubit>().state is! AuthAuthenticated) return;
        await focusCubit.load();
      }),
    );

    // Wave 2 — Idle background work (unlocks stats, network sync, nudges).
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 900), () async {
        if (sl<AuthCubit>().state is! AuthAuthenticated) return;
        await unlocksCubit.load();
        if (sl<AuthCubit>().state is! AuthAuthenticated) return;
        await syncCubit.init();
        if (!kIsWeb && sl<AuthCubit>().state is AuthAuthenticated) {
          await _safeRun(
            'nudges',
            () => sl<NotificationService>().rescheduleDailyNudgesFromSettings(),
          );
        }
      }),
    );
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
            unawaited(context.read<SyncCubit>().reset());
            context.read<TasksCubit>().reset();
            context.read<FocusCubit>().reset();
            context.read<DailyPlanCubit>().reset();
            context.read<UnlocksCubit>().reset();
          }
        },
        child: BlocBuilder<ThemeCubit, ThemeMode>(
          builder: (context, themeMode) {
            return MaterialApp.router(
              title: 'Keystone',
              // showPerformanceOverlay: true,
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: themeMode,
              routerConfig: sl<AppRouter>().router,
            );
          },
        ),
      ),
    );
  }
}
