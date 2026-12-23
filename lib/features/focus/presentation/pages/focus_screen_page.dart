import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show DeviceOrientation, SystemChrome;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/focus_theme_spec.dart';
import '../cubit/focus_cubit.dart';
import '../cubit/focus_state.dart';
import '../themes/theme_registry.dart';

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
    this.themeRegistry,
    this.onThemeChanged,
    this.onWakelockChanged,
    this.loadSavedTheme,
    this.saveTheme,
  });

  final String initialThemeId;
  final Set<String> unlockedIds;
  final String? taskTitle;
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

  ThemeRegistry get _registry => widget.themeRegistry ?? ThemeRegistry.instance;

  @override
  void initState() {
    super.initState();
    _activeThemeId = _registry.byId(widget.initialThemeId).id;
    if (!kIsWeb) {
      try {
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
    if (!kIsWeb) {
      try {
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

    return Scaffold(
      backgroundColor: theme.backgroundColor,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggleThemePills,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(painter: _registry.painterFor(theme.id)),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 20,
                ),
                child: BlocBuilder<FocusCubit, FocusState>(
                  builder: (context, state) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _TopContextBar(theme: theme, state: state),
                        if (_showThemePills) ...[
                          const SizedBox(height: 14),
                          _ThemeSwitcherPills(
                            themes: _registry.all,
                            activeThemeId: theme.id,
                            unlockedIds: widget.unlockedIds,
                            activeTheme: theme,
                            onSelected: _selectTheme,
                          ),
                        ],
                        Expanded(
                          child: _CenterDisplay(
                            theme: theme,
                            state: state,
                            taskTitle: widget.taskTitle,
                          ),
                        ),
                        _ProgressAndControls(theme: theme, state: state),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopContextBar extends StatelessWidget {
  const _TopContextBar({required this.theme, required this.state});

  final FocusThemeSpec theme;
  final FocusState state;

  @override
  Widget build(BuildContext context) {
    final plannedMinutes = switch (state) {
      FocusRunning(:final session) => session.plannedMinutes,
      FocusIdle() || FocusError() => 50,
    };

    return Row(
      children: [
        Text(
          'FOCUS SESSION',
          style: TextStyle(
            color: theme.mutedColor,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.8,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            '|',
            style: TextStyle(
              color: theme.mutedColor.withValues(alpha: 0.45),
              fontSize: 12,
            ),
          ),
        ),
        Text(
          'Block \u00B7 ${plannedMinutes}m',
          style: TextStyle(
            color: theme.digitColor.withValues(alpha: 0.85),
            fontSize: 12,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.6,
          ),
        ),
        const Spacer(),
        Text(
          theme.displayName.toUpperCase(),
          style: TextStyle(
            color: theme.mutedColor.withValues(alpha: 0.75),
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.4,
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
    required this.taskTitle,
  });

  final FocusThemeSpec theme;
  final FocusState state;
  final String? taskTitle;

  @override
  Widget build(BuildContext context) {
    final displayText = switch (state) {
      FocusRunning(:final remainingDuration) => _formatMmSs(remainingDuration),
      FocusIdle() => '50:00',
      FocusError() => '--:--',
    };

    final subtitle = switch (state) {
      FocusError(:final message) => message,
      FocusRunning() || FocusIdle() =>
        (taskTitle != null && taskTitle!.trim().isNotEmpty)
            ? taskTitle!.trim()
            : 'Deep work block',
    };

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            displayText,
            style: TextStyle(
              color: theme.digitColor,
              fontFamily: 'monospace',
              fontSize: 128,
              fontWeight: FontWeight.w700,
              height: 1.0,
              letterSpacing: 2.0,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: theme.mutedColor,
            fontSize: 14,
            fontWeight: FontWeight.w400,
            letterSpacing: 0.4,
          ),
        ),
      ],
    );
  }

  static String _formatMmSs(Duration duration) {
    final totalSeconds = duration.isNegative ? 0 : duration.inSeconds;
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}

class _ProgressAndControls extends StatelessWidget {
  const _ProgressAndControls({required this.theme, required this.state});

  final FocusThemeSpec theme;
  final FocusState state;

  @override
  Widget build(BuildContext context) {
    final progress = switch (state) {
      FocusRunning(:final session, :final remainingDuration) => _progressFor(
        session.plannedMinutes,
        remainingDuration,
      ),
      FocusIdle() || FocusError() => 0.0,
    };

    final cubit = context.read<FocusCubit>();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinearProgressIndicator(
          value: progress,
          minHeight: 2,
          backgroundColor: theme.mutedColor.withValues(alpha: 0.22),
          valueColor: AlwaysStoppedAnimation<Color>(theme.accentColor),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: switch (state) {
            FocusRunning() => [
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
              const SizedBox(width: 12),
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
            FocusIdle() || FocusError() => [
              TextButton(
                onPressed: () => cubit.startBlock(),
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
    required this.themes,
    required this.activeThemeId,
    required this.unlockedIds,
    required this.activeTheme,
    required this.onSelected,
  });

  final List<FocusThemeSpec> themes;
  final String activeThemeId;
  final Set<String> unlockedIds;
  final FocusThemeSpec activeTheme;
  final ValueChanged<FocusThemeSpec> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final spec in themes) ...[
            _ThemePill(
              spec: spec,
              isSelected: spec.id == activeThemeId,
              isLocked: !spec.isFree && !unlockedIds.contains(spec.unlockId),
              activeTheme: activeTheme,
              onTap: () => onSelected(spec),
            ),
            const SizedBox(width: 8),
          ],
        ],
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
