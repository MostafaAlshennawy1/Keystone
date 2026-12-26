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

  // Email-verification deep link (keystone://auth/callback): persist the
  // session before the initial auth route decision so a cold start does not
  // briefly resolve as unauthenticated. Bounded so a stalled platform channel
  // cannot block the first frame forever.
  final deepLinks = sl<AuthDeepLinkService>();
  try {
    await deepLinks
        .handleInitialLink()
        .timeout(const Duration(seconds: 3));
  } on TimeoutException {
    debugPrint('Initial deep link timed out; continuing startup.');
  } catch (error, stack) {
    debugPrint('Initial deep link failed: $error\n$stack');
  }

  runApp(const KeystoneApp());

  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(
      _safeRun('notifications', () => sl<NotificationService>().init()),
    );
    unawaited(
      _safeRun('deep links', () async {
        deepLinks.init();
        final pendingError = deepLinks.pendingErrorMessage;
        if (pendingError != null) {
          deepLinks.pendingErrorMessage = null;
          sl<AuthCubit>().handleAuthRedirectError(pendingError);
        }
      }),
    );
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
    if (sl.isRegistered<LocalDatabase>()) {
      focusCubit.attachDatabase(sl<LocalDatabase>());
    }
    focusCubit.setOnLocalMutation(syncCubit.scheduleCompanionSync);
    dailyPlanCubit.setOnLocalMutation(syncCubit.scheduleCompanionSync);
    unlocksCubit.setOnLocalMutation(syncCubit.scheduleCompanionSync);
    unawaited(context.read<ThemeCubit>().loadTheme(resetIfUnset: true));
    unawaited(context.read<TasksCubit>().loadTasks());
    unawaited(focusCubit.load());
    unawaited(unlocksCubit.load());
    unawaited(syncCubit.init());
    unawaited(
      _safeRun('onboarding', () => sl<AppRouter>().refreshOnboardingFlag()),
    );
    unawaited(
      _safeRun(
        'nudges',
        () => sl<NotificationService>().rescheduleDailyNudgesFromSettings(),
      ),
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
        BlocProvider<AuthCubit>(
          create: (_) => sl<AuthCubit>()..checkAuthStatus(),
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
