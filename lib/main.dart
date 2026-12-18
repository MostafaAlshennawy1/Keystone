import 'dart:async';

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
import 'features/tasks/presentation/cubit/sync_cubit.dart';
import 'features/tasks/presentation/cubit/tasks_cubit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initDependencies();

  // Email-verification deep link (syncpulse://auth/callback): persist the
  // session before first frame so the auth check passes on cold start,
  // then listen for links delivered while the app is already running.
  final deepLinks = sl<AuthDeepLinkService>();
  await deepLinks.handleInitialLink();
  deepLinks.init();

  runApp(const SyncPulseApp());

  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(sl<NotificationService>().init());
    final pendingError = deepLinks.pendingErrorMessage;
    if (pendingError != null) {
      deepLinks.pendingErrorMessage = null;
      sl<AuthCubit>().handleAuthRedirectError(pendingError);
    }
  });
}

/// Root application widget wiring global Cubits, Material 3 themes, and GoRouter.
class SyncPulseApp extends StatelessWidget {
  const SyncPulseApp({super.key});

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
            context.read<SyncCubit>().reset();
            context.read<TasksCubit>().reset();
          }
        },
        child: BlocBuilder<ThemeCubit, ThemeMode>(
          builder: (context, themeMode) {
            return MaterialApp.router(
              title: 'SyncPulse',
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
