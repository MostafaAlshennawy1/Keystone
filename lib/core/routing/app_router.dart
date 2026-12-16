import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/cubit/auth_cubit.dart';
import '../../features/auth/presentation/cubit/auth_state.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/tasks/presentation/pages/task_detail_page.dart';
import '../../features/tasks/presentation/pages/tasks_home_page.dart';

/// Route path constants.
abstract final class AppRoutes {
  static const String login = '/login';
  static const String home = '/';
  static const String taskDetailsPattern = '/tasks/:id';

  static String taskDetails(String id) => '/tasks/$id';
}

/// Bridges a [Stream] (e.g. `AuthCubit.stream`) to a [Listenable] so
/// [GoRouter] re-evaluates `redirect` whenever auth state changes.
class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    _subscription = stream.asBroadcastStream().listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

/// Application router with auth-aware redirects.
class AppRouter {
  AppRouter({required AuthCubit authCubit})
      : _authCubit = authCubit,
        _refreshListenable = GoRouterRefreshStream(authCubit.stream) {
    router = GoRouter(
      initialLocation: AppRoutes.home,
      refreshListenable: _refreshListenable,
      redirect: _redirect,
      routes: [
        GoRoute(
          path: AppRoutes.login,
          builder: (context, state) => const LoginPage(),
        ),
        GoRoute(
          path: AppRoutes.home,
          builder: (context, state) => const TasksHomePage(),
        ),
        GoRoute(
          path: AppRoutes.taskDetailsPattern,
          builder: (context, state) => TaskDetailPage(
            taskId: state.pathParameters['id'] ?? '',
          ),
        ),
      ],
    );
  }

  final AuthCubit _authCubit;
  final GoRouterRefreshStream _refreshListenable;
  late final GoRouter router;

  String? _redirect(BuildContext context, GoRouterState state) {
    final onLogin = state.matchedLocation == AppRoutes.login;

    switch (_authCubit.state) {
      // Session not resolved yet (or an operation is in flight): stay put.
      // The splash/initial frame will be redirected once a definitive state
      // is emitted via refreshListenable.
      case AuthInitial():
      case AuthLoading():
        return null;
      case AuthUnauthenticated():
      case AuthError():
        return onLogin ? null : AppRoutes.login;
      case AuthAuthenticated():
        return onLogin ? AppRoutes.home : null;
    }
  }

  void dispose() {
    router.dispose();
    _refreshListenable.dispose();
  }
}
