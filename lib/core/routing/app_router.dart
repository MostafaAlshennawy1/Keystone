import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/cubit/auth_cubit.dart';
import '../../features/auth/presentation/cubit/auth_state.dart';
import '../../features/auth/presentation/pages/login_page.dart';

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
          builder: (context, state) => const _TasksHomePlaceholder(),
        ),
        GoRoute(
          path: AppRoutes.taskDetailsPattern,
          builder: (context, state) => _TaskDetailsPlaceholder(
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

/// Temporary Tasks Home screen. Replaced by the real task list in Phase 5.
class _TasksHomePlaceholder extends StatelessWidget {
  const _TasksHomePlaceholder();

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthCubit>().state;
    final email = authState is AuthAuthenticated ? authState.email : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('SyncPulse Tasks'),
        actions: [
          IconButton(
            tooltip: 'Log out',
            icon: const Icon(Icons.logout),
            onPressed: () => context.read<AuthCubit>().logout(),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (email != null) Text('Signed in as $email'),
              const SizedBox(height: 12),
              const Text(
                'Tasks Home placeholder — replaced in Phase 5.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Temporary Task Details screen. Replaced in a later phase.
class _TaskDetailsPlaceholder extends StatelessWidget {
  const _TaskDetailsPlaceholder({required this.taskId});

  final String taskId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Task Details')),
      body: Center(child: Text('Task ID: $taskId')),
    );
  }
}
