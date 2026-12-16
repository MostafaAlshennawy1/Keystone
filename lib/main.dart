import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'core/di/injection_container.dart';
import 'core/routing/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/cubit/auth_cubit.dart';
import 'features/tasks/presentation/cubit/sync_cubit.dart';
import 'features/tasks/presentation/cubit/tasks_cubit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initDependencies();
  runApp(const SyncPulseApp());
}

/// Root application widget wiring global Cubits, Material 3 themes, and GoRouter.
class SyncPulseApp extends StatelessWidget {
  const SyncPulseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthCubit>(
          create: (_) => sl<AuthCubit>()..checkAuthStatus(),
        ),
        BlocProvider<TasksCubit>(
          create: (_) => sl<TasksCubit>()..loadTasks(),
        ),
        BlocProvider<SyncCubit>(
          create: (_) => sl<SyncCubit>()..init(),
        ),
      ],
      child: MaterialApp.router(
        title: 'SyncPulse',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.system,
        routerConfig: sl<AppRouter>().router,
      ),
    );
  }
}
