import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../features/auth/presentation/cubit/auth_cubit.dart';
import '../../features/auth/presentation/cubit/auth_state.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/auth/presentation/pages/splash_page.dart';
import '../../features/focus/domain/repositories/focus_repository.dart';
import '../../features/focus/presentation/focus_launch_args.dart';
import '../../features/focus/presentation/pages/focus_history_page.dart';
import '../../features/focus/presentation/pages/focus_screen_page.dart';
import '../../features/onboarding/presentation/pages/onboarding_page.dart';
import '../../features/settings/presentation/pages/settings_page.dart';
import '../../features/settings/presentation/pages/settings_route_page.dart';
import '../../features/tasks/presentation/pages/task_detail_page.dart';
import '../../features/tasks/presentation/pages/tasks_home_page.dart';
import '../../features/unlocks/presentation/cubit/unlocks_cubit.dart';
import '../../features/unlocks/presentation/cubit/unlocks_state.dart';
import '../../features/unlocks/presentation/pages/unlocks_page.dart';
import '../../modules/codeforces/presentation/pages/codeforces_page.dart';
import '../database/local_database.dart';
import '../di/injection_container.dart';

/// Route path constants.
abstract final class AppRoutes {
  static const String splash = '/splash';
  static const String login = '/login';
  static const String home = '/';
  static const String focus = '/focus';
  static const String focusHistory = '/focus/history';
  static const String unlocks = '/unlocks';
  static const String settings = '/settings';
  static const String onboarding = '/onboarding';
  static const String codeforces = '/modules/codeforces';
  static const String taskDetailsPattern = '/tasks/:id';

  static String taskDetails(String id) => '/tasks/$id';
}

/// Bridges a [Stream] (e.g. `AuthCubit.stream`) to a [Listenable] so
/// [GoRouter] re-evaluates `redirect` whenever auth state changes.
class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    _subscription = stream.listen((_) {
      if (!_disposed) {
        notifyListeners();
      }
    });
  }

  late final StreamSubscription<dynamic> _subscription;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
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
      initialLocation: AppRoutes.splash,
      refreshListenable: _refreshListenable,
      redirect: _redirect,
      routes: [
        GoRoute(
          path: AppRoutes.splash,
          builder: (context, state) => const SplashPage(),
        ),
        GoRoute(
          path: AppRoutes.login,
          builder: (context, state) => const LoginPage(),
        ),
        GoRoute(
          path: AppRoutes.home,
          builder: (context, state) => const TasksHomePage(),
        ),
        GoRoute(
          path: AppRoutes.focus,
          builder: (context, state) {
            final launchArgs = state.extra is FocusLaunchArgs
                ? state.extra! as FocusLaunchArgs
                : null;
            UnlocksCubit? unlocksCubit;
            try {
              unlocksCubit = context.read<UnlocksCubit>();
            } catch (_) {
              if (sl.isRegistered<UnlocksCubit>()) {
                unlocksCubit = sl<UnlocksCubit>();
              }
            }
            final activeUnlocks = unlocksCubit != null &&
                    unlocksCubit.state is UnlocksLoaded
                ? (unlocksCubit.state as UnlocksLoaded).activeUnlockIds
                : const <String>{};
            return FocusScreenPage(
              launchArgs: launchArgs,
              taskTitle: launchArgs?.taskTitle,
              unlockedIds: activeUnlocks,
              loadSavedTheme: () async {
                if (!sl.isRegistered<LocalDatabase>()) return null;
                return sl<LocalDatabase>().getSetting('focus.last_theme');
              },
              saveTheme: (themeId) async {
                if (!sl.isRegistered<LocalDatabase>()) return;
                await sl<LocalDatabase>().setSetting(
                  'focus.last_theme',
                  themeId,
                );
              },
              onWakelockChanged: (enabled) async {
                if (kIsWeb) return;
                try {
                  if (enabled) {
                    await WakelockPlus.enable();
                  } else {
                    await WakelockPlus.disable();
                  }
                } catch (_) {}
              },
            );
          },
        ),
        GoRoute(
          path: AppRoutes.unlocks,
          builder: (context, state) {
            UnlocksCubit? unlocksCubit;
            try {
              unlocksCubit = context.read<UnlocksCubit>();
            } catch (_) {
              if (sl.isRegistered<UnlocksCubit>()) {
                unlocksCubit = sl<UnlocksCubit>();
              }
            }
            if (unlocksCubit != null) {
              unawaited(unlocksCubit.load());
              return BlocProvider<UnlocksCubit>.value(
                value: unlocksCubit,
                child: UnlocksPage.connected(),
              );
            }
            return const UnlocksPage(
              availablePoints: 0,
              lifetimePoints: 0,
              currentRating: 800,
              tierName: 'Newbie',
              activeUnlockIds: <String>{},
            );
          },
        ),
        GoRoute(
          path: AppRoutes.focusHistory,
          builder: (context, state) => FocusHistoryPage(
            repository: sl<FocusRepository>(),
          ),
        ),
        GoRoute(
          path: AppRoutes.settings,
          builder: (context, state) => const SettingsRoutePage(),
        ),
        GoRoute(
          path: AppRoutes.onboarding,
          builder: (context, state) => OnboardingPage(
            onSkip: () async {
              await _completeOnboarding();
              if (context.mounted) context.go(AppRoutes.home);
            },
            onGetStarted: () async {
              await _completeOnboarding();
              if (context.mounted) context.go(AppRoutes.home);
            },
          ),
        ),
        GoRoute(
          path: AppRoutes.codeforces,
          builder: (context, state) => const CodeforcesPage(),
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

  bool _onboardingChecked = false;
  bool _showOnboarding = false;

  /// Refreshes the cached onboarding flag from [LocalDatabase] so the
  /// synchronous [_redirect] can route first-launch users to `/onboarding`.
  Future<void> refreshOnboardingFlag() async {
    if (!sl.isRegistered<LocalDatabase>()) return;
    final value = await sl<LocalDatabase>().getSetting(
      SettingsPage.onboardingCompletedKey,
    );
    final shouldShow = value != 'true';
    final changed = !_onboardingChecked || _showOnboarding != shouldShow;
    _onboardingChecked = true;
    _showOnboarding = shouldShow;
    if (changed) {
      router.refresh();
    }
  }

  Future<void> _completeOnboarding() async {
    _onboardingChecked = true;
    _showOnboarding = false;
    if (sl.isRegistered<LocalDatabase>()) {
      await sl<LocalDatabase>().setSetting(
        SettingsPage.onboardingCompletedKey,
        'true',
      );
    }
  }

  String? _redirect(BuildContext context, GoRouterState state) {
    final loc = state.matchedLocation;
    final authState = _authCubit.state;
    if (authState is AuthInitial) {
      return loc == AppRoutes.splash ? null : AppRoutes.splash;
    }
    if (authState is AuthAuthenticated) {
      if (loc == AppRoutes.login || loc == AppRoutes.splash) {
        return (_onboardingChecked && _showOnboarding)
            ? AppRoutes.onboarding
            : AppRoutes.home;
      }
      if (loc == AppRoutes.home && _onboardingChecked && _showOnboarding) {
        return AppRoutes.onboarding;
      }
      return null;
    }
    _onboardingChecked = false;
    _showOnboarding = false;
    return loc == AppRoutes.login ? null : AppRoutes.login;
  }

  void dispose() {
    router.dispose();
    _refreshListenable.dispose();
  }
}
