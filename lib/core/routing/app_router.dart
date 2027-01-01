import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../features/auth/presentation/cubit/auth_cubit.dart';
import '../../features/auth/presentation/cubit/auth_state.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/auth/presentation/pages/reset_password_page.dart';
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
import '../sound/keystone_sound_service.dart';
import '../sound/keystone_sound_types.dart';

/// Route path constants.
abstract final class AppRoutes {
  static const String splash = '/splash';
  static const String login = '/login';
  static const String resetPassword = '/reset-password';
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

class _ConnectedFocusRoute extends StatefulWidget {
  const _ConnectedFocusRoute({
    required this.launchArgs,
    required this.unlockedIds,
  });

  final FocusLaunchArgs? launchArgs;
  final Set<String> unlockedIds;

  @override
  State<_ConnectedFocusRoute> createState() => _ConnectedFocusRouteState();
}

class _ConnectedFocusRouteState extends State<_ConnectedFocusRoute> {
  KeystoneAmbient _ambient = KeystoneAmbient.off;
  KeystoneSoundPack _pack = KeystoneSoundPack.glyphPulse;

  KeystoneSoundService? get _sound =>
      sl.isRegistered<KeystoneSoundService>()
          ? sl<KeystoneSoundService>()
          : null;

  @override
  void initState() {
    super.initState();
    _initSound();
  }

  Future<void> _initSound() async {
    final sound = _sound;
    if (sound == null) return;
    await sound.init();
    if (!mounted) return;
    setState(() {
      _ambient = sound.ambient;
      _pack = sound.pack;
    });
  }

  @override
  void dispose() {
    _sound?.stopAmbient();
    super.dispose();
  }

  String get _ambientShortLabel => switch (_ambient) {
    KeystoneAmbient.off => 'OFF',
    KeystoneAmbient.clockTick => 'CLOCK',
    KeystoneAmbient.rain => 'RAIN',
    KeystoneAmbient.fireplace => 'FIRE',
    KeystoneAmbient.oceanWaves => 'OCEAN',
    KeystoneAmbient.pinkNoise => 'BREEZE',
    KeystoneAmbient.forestNight => 'FOREST',
    KeystoneAmbient.warmDrone => 'DRONE',
    KeystoneAmbient.softThunder => 'THUNDER',
    KeystoneAmbient.tibetanBowl => 'BOWL',
    KeystoneAmbient.libraryHum => 'LIBRARY',
    KeystoneAmbient.lofiVinyl => 'VINYL',
    KeystoneAmbient.brownNoise => 'BROWN',
    KeystoneAmbient.staticNoise => 'STATIC',
  };

  Future<void> _openFocusSoundSheet() async {
    final sound = _sound;
    if (sound == null) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final theme = Theme.of(sheetCtx);
        final cs = theme.colorScheme;
        final hairline = theme.dividerColor;
        return StatefulBuilder(
          builder: (ctx, setSheetState) => SafeArea(
            top: false,
            child: Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: hairline),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                  Text(
                    'Focus Sound',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'AMBIENT BACKGROUND',
                    style: TextStyle(
                      color: cs.onSurfaceVariant,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final mode in KeystoneAmbient.values)
                        ChoiceChip(
                          label: Text(mode.displayName),
                          selected: _ambient == mode,
                          onSelected: (_) async {
                            await sound.setAmbient(mode);
                            if (!mounted) return;
                            setState(() => _ambient = mode);
                            setSheetState(() {});
                          },
                          showCheckmark: false,
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'TIMER & ALERT PACK',
                    style: TextStyle(
                      color: cs.onSurfaceVariant,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final pack in KeystoneSoundPack.values)
                        Builder(
                          builder: (_) {
                            final gate = SettingsPage.unlockIdForSoundPack(pack);
                            final isLocked =
                                gate != null &&
                                !widget.unlockedIds.contains(gate);
                            return ChoiceChip(
                              avatar: isLocked
                                  ? Icon(
                                      Icons.lock_outline_rounded,
                                      size: 14,
                                      color: cs.onSurfaceVariant,
                                    )
                                  : null,
                              label: Text(pack.displayName),
                              selected: _pack == pack && !isLocked,
                              onSelected: (_) async {
                                if (isLocked) {
                                  Navigator.of(sheetCtx).pop();
                                  ScaffoldMessenger.of(context)
                                    ..hideCurrentSnackBar()
                                    ..showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          '${pack.displayName} is locked. Open Unlocks to get it.',
                                        ),
                                        action: SnackBarAction(
                                          label: 'Unlocks',
                                          onPressed: () =>
                                              context.push(AppRoutes.unlocks),
                                        ),
                                      ),
                                    );
                                  return;
                                }
                                await sound.setPack(pack);
                                if (pack != KeystoneSoundPack.silent) {
                                  await sound.playCue(KeystoneCue.timerStart);
                                }
                                if (!mounted) return;
                                setState(() => _pack = pack);
                                setSheetState(() {});
                              },
                              showCheckmark: false,
                            );
                          },
                        ),
                    ],
                  ),
                ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return FocusScreenPage(
      launchArgs: widget.launchArgs,
      taskTitle: widget.launchArgs?.taskTitle,
      unlockedIds: widget.unlockedIds,
      ambientLabel: _ambientShortLabel,
      onCycleAmbient: _sound == null ? null : _openFocusSoundSheet,
      loadSavedTheme: () async {
        if (!sl.isRegistered<LocalDatabase>()) return null;
        return sl<LocalDatabase>().getSetting('focus.last_theme');
      },
      saveTheme: (themeId) async {
        if (!sl.isRegistered<LocalDatabase>()) return;
        await sl<LocalDatabase>().setSetting('focus.last_theme', themeId);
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
            if (unlocksCubit == null) {
              return _ConnectedFocusRoute(
                launchArgs: launchArgs,
                unlockedIds: const <String>{},
              );
            }
            // Reactively rebuild unlockedIds when Wave 2 finishes loading or
            // after purchasing from /unlocks and popping back.
            return BlocBuilder<UnlocksCubit, UnlocksState>(
              bloc: unlocksCubit,
              builder: (context, unlocksState) {
                final activeUnlocks = unlocksState is UnlocksLoaded
                    ? unlocksState.activeUnlockIds
                    : const <String>{};
                return _ConnectedFocusRoute(
                  launchArgs: launchArgs,
                  unlockedIds: activeUnlocks,
                );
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
          path: AppRoutes.resetPassword,
          builder: (context, state) {
            final authState = _authCubit.state;
            final email = authState is AuthPasswordResetRequired
                ? authState.email
                : '';
            return ResetPasswordPage(email: email);
          },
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
    if (authState is AuthPasswordResetRequired) {
      return loc == AppRoutes.resetPassword ? null : AppRoutes.resetPassword;
    }
    if (authState is AuthLoading || authState is AuthError) {
      return null;
    }
    if (authState is AuthAuthenticated) {
      if (loc == AppRoutes.login ||
          loc == AppRoutes.splash ||
          loc == AppRoutes.resetPassword) {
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
