import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, PlatformDispatcher;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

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

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<ThemeCubit>(create: (_) => sl<ThemeCubit>()..loadTheme()),
        BlocProvider<AuthCubit>(
          create: (_) => sl<AuthCubit>()..checkAuthStatus(),
        ),
        BlocProvider<TasksCubit>(
          create: (_) {
            final cubit = sl<TasksCubit>();
            if (sl<AuthCubit>().state is AuthAuthenticated) {
              cubit.loadTasks();
            }
            return cubit;
          },
        ),
        BlocProvider<FocusCubit>.value(
          value: sl<FocusCubit>()..load(),
        ),
        BlocProvider<DailyPlanCubit>.value(
          value: sl<DailyPlanCubit>(),
        ),
        BlocProvider<UnlocksCubit>.value(
          value: sl<UnlocksCubit>()..load(),
        ),
        BlocProvider<SyncCubit>(
          create: (_) {
            final cubit = sl<SyncCubit>();
            if (sl<AuthCubit>().state is AuthAuthenticated) {
              cubit.init();
            }
            return cubit;
          },
        ),
      ],
      child: BlocListener<AuthCubit, AuthState>(
        listenWhen: (prev, curr) => prev.runtimeType != curr.runtimeType,
        listener: (context, state) {
          if (state is AuthAuthenticated) {
            context.read<TasksCubit>().loadTasks();
            context.read<SyncCubit>().init();
          } else if (state is AuthUnauthenticated) {
            unawaited(context.read<SyncCubit>().reset());
            context.read<TasksCubit>().reset();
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
