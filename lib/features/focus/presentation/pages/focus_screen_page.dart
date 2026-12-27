import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerScrollEvent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show DeviceOrientation, SystemChrome, SystemUiMode;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';

import '../../domain/entities/focus_theme_spec.dart';
import '../cubit/focus_cubit.dart';
import '../cubit/focus_state.dart';
import '../focus_launch_args.dart';
import '../themes/theme_registry.dart';
import '../widgets/focus_duration_picker.dart';

/// Optional hook for keeping the screen awake without coupling to a plugin.
typedef WakelockCallback = Future<void> Function(bool enabled);

/// Optional hook for loading the persisted `'focus.last_theme'` value.
typedef LoadSavedThemeCallback = Future<String?> Function();

/// Optional hook for persisting `'focus.last_theme'` changes.
typedef SaveThemeCallback = Future<void> Function(String themeId);

/// Editorial landscape focus timer screen consuming [FocusCubit] and [ThemeRegistry].
class FocusScreenPage extends StatefulWidget {
  const FocusScreenPage({
    super.key,
    this.initialThemeId = 'pomodoro',
    this.unlockedIds = const <String>{},
    this.taskTitle,
    this.launchArgs,
    this.themeRegistry,
    this.onThemeChanged,
    this.onWakelockChanged,
    this.loadSavedTheme,
    this.saveTheme,
  });

  final String initialThemeId;
  final Set<String> unlockedIds;
  final String? taskTitle;
  final FocusLaunchArgs? launchArgs;
  final ThemeRegistry? themeRegistry;
  final ValueChanged<String>? onThemeChanged;
  final WakelockCallback? onWakelockChanged;
  final LoadSavedThemeCallback? loadSavedTheme;
  final SaveThemeCallback? saveTheme;

  @override
  State<FocusScreenPage> createState() => _FocusScreenPageState();
}

class _FocusScreenPageState extends State<FocusScreenPage> {
  late String _activeThemeId;
  bool _showThemePills = false;
  final ScrollController _themeScrollController = ScrollController();

  ThemeRegistry get _registry => widget.themeRegistry ?? ThemeRegistry.instance;

  @override
  void initState() {
    super.initState();
    _activeThemeId = _registry.byId(widget.initialThemeId).id;
    if (!kIsWeb) {
      try {
        unawaited(
          SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
        );
        unawaited(
          SystemChrome.setPreferredOrientations(const [
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ]),
        );
      } catch (_) {}
    }
    final loadSaved = widget.loadSavedTheme;
    if (loadSaved != null) {
      unawaited(_restoreSavedTheme(loadSaved));
    }
    final wakelock = widget.onWakelockChanged;
    if (wakelock != null) {
      unawaited(wakelock(true));
    }
    final initialMinutes = widget.launchArgs?.initialMinutes;
    if (initialMinutes != null) {
      final cubit = context.read<FocusCubit>();
      if (cubit.state is FocusIdle) {
        cubit.selectDuration(initialMinutes);
      }
    }
  }

  Future<void> _restoreSavedTheme(LoadSavedThemeCallback loadSaved) async {
    try {
      final savedId = await loadSaved();
      if (!mounted || savedId == null || savedId.isEmpty) return;
      final resolved = _registry.byId(savedId).id;
      if (resolved != _activeThemeId) {
        setState(() => _activeThemeId = resolved);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _themeScrollController.dispose();
    if (!kIsWeb) {
      try {
        unawaited(
          SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge),
        );
        unawaited(SystemChrome.setPreferredOrientations(DeviceOrientation.values));
      } catch (_) {}
    }
    final wakelock = widget.onWakelockChanged;
    if (wakelock != null) {
      unawaited(wakelock(false));
    }
    super.dispose();
  }

  void _toggleThemePills() {
    setState(() => _showThemePills = !_showThemePills);
  }

  void _selectTheme(FocusThemeSpec spec) {
    if (!spec.isFree && !widget.unlockedIds.contains(spec.unlockId)) {
      return;
    }
    setState(() {
      _activeThemeId = spec.id;
      _showThemePills = false;
    });
    widget.onThemeChanged?.call(spec.id);
    final save = widget.saveTheme;
    if (save != null) {
      unawaited(save(spec.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = _registry.byId(_activeThemeId);
    final gradientEnd = theme.backgroundGradientEnd;

    return Scaffold(
      backgroundColor: theme.backgroundColor,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggleThemePills,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: gradientEnd != null
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [theme.backgroundColor, gradientEnd],
                        ),
                      ),
                      child: CustomPaint(painter: _registry.painterFor(theme.id)),
                    )
                  : CustomPaint(painter: _registry.painterFor(theme.id)),
            ),
            Builder(
              builder: (context) {
                final mqPad = MediaQuery.paddingOf(context);
                // Symmetric horizontal padding keeps the timer dead-center on
                // Android phones with a camera cutout on one side while the
                // backdrop stays full-bleed behind the cutout.
                final sidePad = math.max(mqPad.left, mqPad.right) + 32;
                final topPad = mqPad.top + 20;
                final bottomPad = mqPad.bottom + 20;
                return Padding(
                  padding: EdgeInsets.fromLTRB(
                    sidePad,
                    topPad,
                    sidePad,
                    bottomPad,
                  ),
                  child: BlocBuilder<FocusCubit, FocusState>(
                    builder: (context, state) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _TopContextBar(
                            theme: theme,
                            state: state,
                            onClose: () {
                              try {
                                if (context.canPop()) {
                                  context.pop();
                                } else {
                                  context.go(AppRoutes.home);
                                }
                              } catch (_) {
                                Navigator.of(context).maybePop();
                              }
                            },
                          ),
                          // Keeping _ThemeSwitcherPills mounted via Offstage
                          // preserves its exact horizontal scroll offset when
                          // hidden and re-opened.
                          Offstage(
                            offstage: !_showThemePills,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 14),
                              child: _ThemeSwitcherPills(
                                controller: _themeScrollController,
                                themes: _registry.all,
                                activeThemeId: theme.id,
                                unlockedIds: widget.unlockedIds,
                                activeTheme: theme,
                                onSelected: _selectTheme,
                              ),
                            ),
                          ),
                          Expanded(
                            child: _CenterDisplay(
                              theme: theme,
                              state: state,
                            ),
                          ),
                          _ProgressAndControls(
                            theme: theme,
                            state: state,
                            taskTitle: widget.taskTitle,
                            launchArgs: widget.launchArgs,
                          ),
                        ],
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TopContextBar extends StatelessWidget {
  const _TopContextBar({
    required this.theme,
    required this.state,
    required this.onClose,
  });

  final FocusThemeSpec theme;
  final FocusState state;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final isBreak = state is FocusBreak;
    final plannedMinutes = switch (state) {
      FocusRunning(:final session) => session.plannedMinutes,
      FocusBreak(:final plannedMinutes) => plannedMinutes,
      FocusIdle(:final selectedMinutes) => selectedMinutes,
      FocusError() => 50,
    };

    return Row(
      children: [
        Text(
          isBreak ? 'SHORT BREAK' : 'FOCUS SESSION',
          style: TextStyle(
            color: theme.mutedColor,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.8,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            '·',
            style: TextStyle(
              color: theme.mutedColor.withValues(alpha: 0.45),
              fontSize: 12,
            ),
          ),
        ),
        Text(
          theme.displayName.toUpperCase(),
          style: TextStyle(
            color: theme.mutedColor.withValues(alpha: 0.75),
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.4,
          ),
        ),
        const Spacer(),
        Text(
          isBreak
              ? 'Break \u00B7 ${plannedMinutes}m'
              : 'Block \u00B7 ${plannedMinutes}m',
          style: TextStyle(
            color: theme.digitColor.withValues(alpha: 0.85),
            fontSize: 12,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(width: 12),
        Tooltip(
          message: 'Close focus',
          child: InkWell(
            key: const Key('focus_close_button'),
            onTap: onClose,
            borderRadius: BorderRadius.circular(999),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(
                Icons.close_rounded,
                size: 18,
                color: theme.mutedColor.withValues(alpha: 0.85),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CenterDisplay extends StatelessWidget {
  const _CenterDisplay({
    required this.theme,
    required this.state,
  });

  final FocusThemeSpec theme;
  final FocusState state;

  @override
  Widget build(BuildContext context) {
    final (minutesText, secondsText) = switch (state) {
      FocusRunning(:final remainingDuration) => _splitMmSs(remainingDuration),
      FocusBreak(:final remainingDuration) => _splitMmSs(remainingDuration),
      FocusIdle(:final selectedMinutes) => (
        selectedMinutes.toString().padLeft(2, '0'),
        '00',
      ),
      FocusError() => ('--', '--'),
    };
    final isPaused = switch (state) {
      FocusRunning(:final isPaused) => isPaused,
      FocusBreak(:final isPaused) => isPaused,
      _ => false,
    };

    final digitStyle = TextStyle(
      color: isPaused
          ? theme.digitColor.withValues(alpha: 0.6)
          : theme.digitColor,
      fontFamily: 'monospace',
      fontSize: 128,
      fontWeight: FontWeight.w700,
      height: 1.0,
      letterSpacing: 2.0,
      fontFeatures: const [FontFeature.tabularFigures()],
      shadows: theme.digitShadows,
    );

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (theme.showPixelTomato) ...[
          const _PixelTomato(size: 46),
          const SizedBox(height: 16),
        ],
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(minutesText, style: digitStyle),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ColonDot(
                      color: theme.digitColor,
                      shadows: theme.digitShadows,
                    ),
                    const SizedBox(height: 22),
                    _ColonDot(
                      color: theme.digitColor,
                      shadows: theme.digitShadows,
                    ),
                  ],
                ),
              ),
              Text(secondsText, style: digitStyle),
            ],
          ),
        ),
        if (isPaused) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              border: Border.all(
                color: theme.accentColor.withValues(alpha: 0.6),
              ),
              borderRadius: const BorderRadius.all(Radius.circular(12)),
            ),
            child: Text(
              'PAUSED',
              style: TextStyle(
                color: theme.accentColor,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.6,
              ),
            ),
          ),
        ],
      ],
    );
  }

  static (String, String) _splitMmSs(Duration duration) {
    final totalSeconds = duration.isNegative ? 0 : duration.inSeconds;
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return (minutes, seconds);
  }
}

class _ColonDot extends StatelessWidget {
  const _ColonDot({required this.color, required this.shadows});

  final Color color;
  final List<Shadow> shadows;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: shadows.isEmpty
            ? null
            : [
                for (final s in shadows)
                  BoxShadow(
                    color: s.color,
                    offset: s.offset,
                    blurRadius: s.blurRadius,
                  ),
              ],
      ),
    );
  }
}

class _PixelTomato extends StatelessWidget {
  const _PixelTomato({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 0.9,
      child: const CustomPaint(painter: _PixelTomatoPainter()),
    );
  }
}

class _PixelTomatoPainter extends CustomPainter {
  const _PixelTomatoPainter();

  static const List<String> _sprite = [
    '....GG....',
    '...GGGG...',
    '..HHHHHH..',
    '.HRRRRRRR.',
    '.HRRRRRRR.',
    '.RRRRRRRR.',
    '..RRRRRR..',
    '...RRRR...',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    const cols = 10;
    const rows = 8;
    final cellW = size.width / cols;
    final cellH = size.height / rows;
    final bodyPaint = Paint()..color = const Color(0xFFE05A2B);
    final highlightPaint = Paint()..color = const Color(0xFFF07B52);
    final stemPaint = Paint()..color = const Color(0xFF5A9E54);

    for (var r = 0; r < rows; r++) {
      final line = _sprite[r];
      for (var c = 0; c < cols; c++) {
        final ch = line[c];
        if (ch == '.') continue;
        final paint = switch (ch) {
          'G' => stemPaint,
          'H' => highlightPaint,
          _ => bodyPaint,
        };
        canvas.drawRect(
          Rect.fromLTWH(c * cellW, r * cellH, cellW + 0.5, cellH + 0.5),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PixelTomatoPainter oldDelegate) => false;
}

class _ProgressAndControls extends StatelessWidget {
  const _ProgressAndControls({
    required this.theme,
    required this.state,
    required this.taskTitle,
    required this.launchArgs,
  });

  final FocusThemeSpec theme;
  final FocusState state;
  final String? taskTitle;
  final FocusLaunchArgs? launchArgs;

  String? _resolveTaskTitle(FocusState state) {
    final candidate = switch (state) {
      FocusRunning(:final activeTaskTitle) =>
        activeTaskTitle ?? launchArgs?.taskTitle ?? taskTitle,
      FocusBreak() => null,
      FocusIdle() || FocusError() => launchArgs?.taskTitle ?? taskTitle,
    };
    if (candidate == null) return null;
    final trimmed = candidate.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final progress = switch (state) {
      FocusRunning(:final session, :final remainingDuration) => _progressFor(
        session.plannedMinutes,
        remainingDuration,
      ),
      FocusBreak(:final plannedMinutes, :final remainingDuration) =>
        _progressFor(plannedMinutes, remainingDuration),
      FocusIdle() || FocusError() => 0.0,
    };

    final activeTaskTitle = _resolveTaskTitle(state);
    final selectedMinutes = switch (state) {
      FocusIdle(:final selectedMinutes) => selectedMinutes,
      FocusRunning(:final session) => session.plannedMinutes,
      FocusBreak(:final plannedMinutes) => plannedMinutes,
      FocusError() => (launchArgs?.initialMinutes ?? 50).clamp(5, 180),
    };
    final isIdleOrError = state is FocusIdle || state is FocusError;

    final subtitle = switch (state) {
      FocusError(:final message) => message,
      FocusBreak() => 'Short break — rest your eyes',
      FocusRunning() || FocusIdle() => activeTaskTitle ?? 'Deep work block',
    };

    final cubit = context.read<FocusCubit>();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isIdleOrError) ...[
          FocusDurationPicker(
            selectedMinutes: selectedMinutes,
            theme: theme,
            onChanged: cubit.selectDuration,
          ),
          const SizedBox(height: 12),
        ],
        LinearProgressIndicator(
          value: progress,
          minHeight: 2,
          backgroundColor: theme.mutedColor.withValues(alpha: 0.22),
          valueColor: AlwaysStoppedAnimation<Color>(theme.accentColor),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: activeTaskTitle != null && state is! FocusError
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: theme.backgroundColor,
                          border: Border.all(
                            color: theme.mutedColor.withValues(alpha: 0.35),
                            width: 1,
                          ),
                          borderRadius: const BorderRadius.all(
                            Radius.circular(12),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.link,
                              size: 13,
                              color: theme.accentColor,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                activeTaskTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: theme.digitColor.withValues(
                                    alpha: 0.88,
                                  ),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: theme.mutedColor.withValues(alpha: 0.82),
                        fontSize: 13,
                        fontWeight: FontWeight.w400,
                        letterSpacing: 0.3,
                      ),
                    ),
            ),
            const SizedBox(width: 16),
            ...switch (state) {
              FocusRunning(:final isPaused) => [
                TextButton(
                  onPressed: cubit.abandonBlock,
                  style: TextButton.styleFrom(
                    foregroundColor: theme.mutedColor,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(Radius.circular(4)),
                    ),
                  ),
                  child: const Text(
                    'END BLOCK',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: isPaused ? cubit.resumeBlock : cubit.pauseBlock,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.digitColor,
                    side: BorderSide(
                      color: isPaused
                          ? theme.accentColor
                          : theme.mutedColor.withValues(alpha: 0.45),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(Radius.circular(4)),
                    ),
                  ),
                  child: Text(
                    isPaused ? 'RESUME' : 'PAUSE',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                TextButton(
                  onPressed: cubit.finishBlock,
                  style: TextButton.styleFrom(
                    backgroundColor: theme.accentColor,
                    foregroundColor: theme.backgroundColor,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(Radius.circular(4)),
                    ),
                  ),
                  child: const Text(
                    'FINISH',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ],
              FocusBreak() => [
                TextButton(
                  onPressed: cubit.endBreak,
                  style: TextButton.styleFrom(
                    backgroundColor: theme.accentColor,
                    foregroundColor: theme.backgroundColor,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(Radius.circular(4)),
                    ),
                  ),
                  child: const Text(
                    'END BREAK',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ],
              FocusIdle() || FocusError() => [
                _BreakPill(
                  theme: theme,
                  onSelectBreak: (minutes) =>
                      cubit.startBreak(minutes: minutes),
                ),
                const SizedBox(width: 12),
                TextButton(
                  onPressed: () => cubit.startBlock(
                    taskId: launchArgs?.taskId,
                    taskTitle: launchArgs?.taskTitle ?? taskTitle,
                    plannedMinutes: selectedMinutes,
                  ),
                  style: TextButton.styleFrom(
                    backgroundColor: theme.accentColor,
                    foregroundColor: theme.backgroundColor,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(Radius.circular(4)),
                    ),
                  ),
                  child: const Text(
                    'START BLOCK',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ],
            },
          ],
        ),
      ],
    );
  }

  static double _progressFor(int plannedMinutes, Duration remainingDuration) {
    final totalSeconds = plannedMinutes * 60;
    if (totalSeconds <= 0) return 1.0;
    final remaining = remainingDuration.inSeconds.clamp(0, totalSeconds);
    return ((totalSeconds - remaining) / totalSeconds).clamp(0.0, 1.0);
  }
}

class _ThemeSwitcherPills extends StatelessWidget {
  const _ThemeSwitcherPills({
    required this.controller,
    required this.themes,
    required this.activeThemeId,
    required this.unlockedIds,
    required this.activeTheme,
    required this.onSelected,
  });

  final ScrollController controller;
  final List<FocusThemeSpec> themes;
  final String activeThemeId;
  final Set<String> unlockedIds;
  final FocusThemeSpec activeTheme;
  final ValueChanged<FocusThemeSpec> onSelected;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        height: 36,
        child: Listener(
          onPointerSignal: (event) {
            if (event is PointerScrollEvent && controller.hasClients) {
              final delta = event.scrollDelta.dy != 0
                  ? event.scrollDelta.dy
                  : event.scrollDelta.dx;
              final target = (controller.offset + delta).clamp(
                controller.position.minScrollExtent,
                controller.position.maxScrollExtent,
              );
              controller.jumpTo(target);
            }
          },
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: const {
                PointerDeviceKind.touch,
                PointerDeviceKind.mouse,
                PointerDeviceKind.trackpad,
                PointerDeviceKind.stylus,
              },
            ),
            child: ListView.separated(
              controller: controller,
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              itemCount: themes.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final spec = themes[index];
                return _ThemePill(
                  spec: spec,
                  isSelected: spec.id == activeThemeId,
                  isLocked:
                      !spec.isFree && !unlockedIds.contains(spec.unlockId),
                  activeTheme: activeTheme,
                  onTap: () => onSelected(spec),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemePill extends StatelessWidget {
  const _ThemePill({
    required this.spec,
    required this.isSelected,
    required this.isLocked,
    required this.activeTheme,
    required this.onTap,
  });

  final FocusThemeSpec spec;
  final bool isSelected;
  final bool isLocked;
  final FocusThemeSpec activeTheme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = isSelected
        ? activeTheme.accentColor
        : activeTheme.mutedColor.withValues(alpha: 0.35);
    final fillColor = isSelected
        ? activeTheme.accentColor.withValues(alpha: 0.16)
        : activeTheme.backgroundColor.withValues(alpha: 0.72);
    final labelColor = isLocked
        ? activeTheme.mutedColor.withValues(alpha: 0.50)
        : (isSelected ? activeTheme.digitColor : activeTheme.mutedColor);

    return GestureDetector(
      onTap: isLocked ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: fillColor,
          border: Border.all(color: borderColor, width: 1),
          borderRadius: const BorderRadius.all(Radius.circular(16)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: spec.accentColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              spec.displayName,
              style: TextStyle(
                color: labelColor,
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
            if (isLocked) ...[
              const SizedBox(width: 4),
              Icon(Icons.lock_outline, size: 12, color: labelColor),
            ],
          ],
        ),
      ),
    );
  }
}

class _BreakPill extends StatelessWidget {
  const _BreakPill({
    required this.theme,
    required this.onSelectBreak,
  });

  final FocusThemeSpec theme;
  final ValueChanged<int> onSelectBreak;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: theme.backgroundColor.withValues(alpha: 0.72),
        border: Border.all(
          color: theme.mutedColor.withValues(alpha: 0.35),
          width: 1,
        ),
        borderRadius: const BorderRadius.all(Radius.circular(16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Take a break',
            style: TextStyle(
              color: theme.mutedColor,
              fontSize: 11,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(width: 6),
          _BreakChip(label: '5m', theme: theme, onTap: () => onSelectBreak(5)),
          const SizedBox(width: 4),
          _BreakChip(
            label: '10m',
            theme: theme,
            onTap: () => onSelectBreak(10),
          ),
        ],
      ),
    );
  }
}

class _BreakChip extends StatelessWidget {
  const _BreakChip({
    required this.label,
    required this.theme,
    required this.onTap,
  });

  final String label;
  final FocusThemeSpec theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.all(Radius.circular(10)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          border: Border.all(
            color: theme.accentColor.withValues(alpha: 0.45),
            width: 1,
          ),
          borderRadius: const BorderRadius.all(Radius.circular(10)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: theme.digitColor.withValues(alpha: 0.9),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
