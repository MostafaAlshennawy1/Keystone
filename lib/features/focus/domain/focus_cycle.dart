import 'dart:convert';

import 'package:equatable/equatable.dart';

/// Preset definition for chained Pomodoro / Deep Work cycles.
class FocusCyclePreset extends Equatable {
  const FocusCyclePreset({
    required this.id,
    required this.label,
    required this.totalLegs,
    required this.focusMinutes,
    required this.breakMinutes,
  });

  final String id;
  final String label;
  final int totalLegs;
  final int focusMinutes;
  final int breakMinutes;

  static const single = FocusCyclePreset(
    id: 'single',
    label: 'Single',
    totalLegs: 1,
    focusMinutes: 50,
    breakMinutes: 0,
  );
  static const deep2x50 = FocusCyclePreset(
    id: '2x50',
    label: '2 × 50m + 10m',
    totalLegs: 2,
    focusMinutes: 50,
    breakMinutes: 10,
  );
  static const classic4x25 = FocusCyclePreset(
    id: '4x25',
    label: '4 × 25m + 5m',
    totalLegs: 4,
    focusMinutes: 25,
    breakMinutes: 5,
  );

  static const List<FocusCyclePreset> defaults = [
    single,
    deep2x50,
    classic4x25,
  ];

  @override
  List<Object?> get props => [id, label, totalLegs, focusMinutes, breakMinutes];
}

/// Persisted local state for an active multi-leg focus/break queue.
/// Breaks are strictly local and NEVER written to `focus_sessions`.
class FocusCycleState extends Equatable {
  const FocusCycleState({
    required this.presetId,
    required this.currentLeg,
    required this.totalLegs,
    required this.focusMinutes,
    required this.breakMinutes,
    required this.phase,
    this.breakEndsAtUtc,
  });

  static const String settingKey = 'focus.active_cycle_json';
  static const String phaseFocus = 'focus';
  static const String phaseBreak = 'break';

  final String presetId;
  final int currentLeg;
  final int totalLegs;
  final int focusMinutes;
  final int breakMinutes;
  final String phase;
  final DateTime? breakEndsAtUtc;

  bool get hasNextLeg => currentLeg < totalLegs;
  bool get isBreakExpired =>
      phase == phaseBreak &&
      breakEndsAtUtc != null &&
      !DateTime.now().toUtc().isBefore(breakEndsAtUtc!);

  String toJsonString() => jsonEncode({
    'presetId': presetId,
    'currentLeg': currentLeg,
    'totalLegs': totalLegs,
    'focusMinutes': focusMinutes,
    'breakMinutes': breakMinutes,
    'phase': phase,
    'breakEndsAtUtc': breakEndsAtUtc?.toUtc().toIso8601String(),
  });

  static FocusCycleState? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final breakRaw = map['breakEndsAtUtc'] as String?;
      return FocusCycleState(
        presetId: (map['presetId'] as String?) ?? 'custom',
        currentLeg: (map['currentLeg'] as int?) ?? 1,
        totalLegs: (map['totalLegs'] as int?) ?? 1,
        focusMinutes: (map['focusMinutes'] as int?) ?? 50,
        breakMinutes: (map['breakMinutes'] as int?) ?? 5,
        phase: (map['phase'] as String?) ?? phaseFocus,
        breakEndsAtUtc: breakRaw == null
            ? null
            : DateTime.tryParse(breakRaw)?.toUtc(),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  List<Object?> get props => [
    presetId,
    currentLeg,
    totalLegs,
    focusMinutes,
    breakMinutes,
    phase,
    breakEndsAtUtc,
  ];
}
