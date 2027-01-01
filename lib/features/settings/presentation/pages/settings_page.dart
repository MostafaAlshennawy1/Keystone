import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../../../core/sound/keystone_sound_types.dart';

/// Unified application settings screen with a flat Carbon / Bone / Ember
/// adaptive dark and light palette.
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.themeMode,
    required this.onThemeChanged,
    required this.weekStartDay,
    required this.onWeekStartChanged,
    required this.morningNudgeEnabled,
    required this.onMorningNudgeChanged,
    required this.eveningNudgeEnabled,
    required this.onEveningNudgeChanged,
    required this.taskRemindersEnabled,
    required this.onTaskRemindersChanged,
    required this.quietHoursEnabled,
    required this.onQuietHoursChanged,
    this.quietHoursRangeLabel = '22:00 – 07:00',
    this.onPickQuietHours,
    this.soundPack,
    this.onSoundPackChanged,
    this.onPreviewSound,
    this.unlockedIds = const <String>{},
    this.onLockedSoundPackTap,
    this.defaultAmbient,
    this.onDefaultAmbientChanged,
    this.ambientVolume,
    this.onAmbientVolumeChanged,
    this.cueVolume,
    this.onCueVolumeChanged,
    this.autoStopAmbientOnPause,
    this.onAutoStopAmbientOnPauseChanged,
    this.widgetTheme,
    this.onWidgetThemeChanged,
    this.onExportMarkdownCsv,
    this.taskAlertChimesEnabled,
    this.onTaskAlertChimesChanged,
    this.onOpenOptionalModules,
    this.onOpenFocusHistory,
    this.onOpenBackupRestore,
    this.onOpenSyncSummary,
    this.onShowWelcomeCards,
    this.accountEmail,
    this.pendingSyncCount = 0,
    this.onSignOut,
    this.onDeleteAccount,
  });

  // `app_settings` persistence keys.
  static const String weekStartKey = 'settings.week_start';
  static const String morningNudgeKey = 'settings.notif.morning';
  static const String eveningNudgeKey = 'settings.notif.evening';
  static const String taskRemindersKey = 'settings.notif.tasks';
  static const String quietHoursEnabledKey = 'settings.notif.quiet_enabled';
  static const String quietHoursStartKey = 'settings.notif.quiet_start';
  static const String quietHoursEndKey = 'settings.notif.quiet_end';
  static const String onboardingCompletedKey = 'onboarding.completed';

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;

  /// ISO weekday: `1` = Monday, `6` = Saturday, `7` = Sunday.
  final int weekStartDay;
  final ValueChanged<int> onWeekStartChanged;

  final bool morningNudgeEnabled;
  final ValueChanged<bool> onMorningNudgeChanged;

  final bool eveningNudgeEnabled;
  final ValueChanged<bool> onEveningNudgeChanged;

  final bool taskRemindersEnabled;
  final ValueChanged<bool> onTaskRemindersChanged;

  final bool quietHoursEnabled;
  final ValueChanged<bool> onQuietHoursChanged;

  final String quietHoursRangeLabel;
  final VoidCallback? onPickQuietHours;

  final KeystoneSoundPack? soundPack;
  final ValueChanged<KeystoneSoundPack>? onSoundPackChanged;
  final VoidCallback? onPreviewSound;
  final Set<String> unlockedIds;
  final ValueChanged<KeystoneSoundPack>? onLockedSoundPackTap;
  final KeystoneAmbient? defaultAmbient;

  static String? unlockIdForSoundPack(KeystoneSoundPack pack) {
    switch (pack) {
      case KeystoneSoundPack.glyphPulse:
      case KeystoneSoundPack.silent:
        return null;
      case KeystoneSoundPack.crystalPing:
        return 'sound.crystal';
      case KeystoneSoundPack.warmWood:
        return 'sound.wood';
      case KeystoneSoundPack.retro8Bit:
        return 'sound.retro8bit';
      case KeystoneSoundPack.analogClick:
        return 'sound.analog';
    }
  }
  final ValueChanged<KeystoneAmbient>? onDefaultAmbientChanged;
  final double? ambientVolume;
  final ValueChanged<double>? onAmbientVolumeChanged;
  final double? cueVolume;
  final ValueChanged<double>? onCueVolumeChanged;
  final bool? autoStopAmbientOnPause;
  final ValueChanged<bool>? onAutoStopAmbientOnPauseChanged;
  final String? widgetTheme;
  final ValueChanged<String>? onWidgetThemeChanged;
  final VoidCallback? onExportMarkdownCsv;
  final bool? taskAlertChimesEnabled;
  final ValueChanged<bool>? onTaskAlertChimesChanged;

  final VoidCallback? onOpenOptionalModules;
  final VoidCallback? onOpenFocusHistory;
  final VoidCallback? onOpenBackupRestore;
  final VoidCallback? onOpenSyncSummary;
  final VoidCallback? onShowWelcomeCards;

  final String? accountEmail;
  final int pendingSyncCount;
  final VoidCallback? onSignOut;
  final VoidCallback? onDeleteAccount;

  Future<void> _handleSignOut(BuildContext context, _SettingsPalette p) async {
    // Item 1: delegate straight to the shared single-confirmation flow
    // (confirmAndSignOut) so Settings never shows two dialogs back-to-back.
    onSignOut?.call();
  }

  Future<void> _handleDeleteAccount(
    BuildContext context,
    _SettingsPalette p,
  ) async {
    final callback = onDeleteAccount;
    if (callback == null) return;

    final step1Confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: p.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: p.hairline),
        ),
        title: Text(
          'Delete Account?',
          style: TextStyle(color: p.ink, fontWeight: FontWeight.w700),
        ),
        content: Text(
          'This permanently deletes your account, tasks, habits, and focus history. This action cannot be undone.',
          style: TextStyle(color: p.muted, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text('Cancel', style: TextStyle(color: p.muted)),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: p.ember,
              foregroundColor: p.onEmber,
              elevation: 0,
            ),
            child: const Text('Continue'),
          ),
        ],
      ),
    );

    if (step1Confirmed != true || !context.mounted) return;

    final step2Confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => _ConfirmDeleteDialog(palette: p),
    );

    if (step2Confirmed == true) {
      callback();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final p = isDark ? _SettingsPalette.dark : _SettingsPalette.light;

    final hasInAppSoundSection =
        soundPack != null ||
        cueVolume != null ||
        taskAlertChimesEnabled != null;

    final hasFocusAudioSection =
        defaultAmbient != null ||
        ambientVolume != null ||
        autoStopAmbientOnPause != null;

    final hasWorkspaceSection =
        onOpenOptionalModules != null ||
        onOpenFocusHistory != null ||
        onOpenBackupRestore != null ||
        onOpenSyncSummary != null ||
        onShowWelcomeCards != null;

    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        backgroundColor: p.background,
        foregroundColor: p.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'Settings',
          style: TextStyle(
            color: p.ink,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: p.hairline),
        ),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
            children: [
          _SectionLabel(label: 'APPEARANCE', palette: p),
          _SettingsCard(
            palette: p,
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Theme',
                      style: TextStyle(
                        color: p.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _SegmentedRow<ThemeMode>(
                      palette: p,
                      selected: themeMode,
                      onSelected: onThemeChanged,
                      options: const [
                        _SegmentOption(value: ThemeMode.system, label: 'System'),
                        _SegmentOption(value: ThemeMode.light, label: 'Light'),
                        _SegmentOption(value: ThemeMode.dark, label: 'Dark'),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _SectionLabel(label: 'CALENDAR', palette: p),
          _SettingsCard(
            palette: p,
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Week Starts On',
                      style: TextStyle(
                        color: p.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _SegmentedRow<int>(
                      palette: p,
                      selected: weekStartDay,
                      onSelected: onWeekStartChanged,
                      options: const [
                        _SegmentOption(value: DateTime.saturday, label: 'Sat'),
                        _SegmentOption(value: DateTime.sunday, label: 'Sun'),
                        _SegmentOption(value: DateTime.monday, label: 'Mon'),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _SectionLabel(label: 'NOTIFICATIONS', palette: p),
          _SettingsCard(
            palette: p,
            children: [
              _ToggleTile(
                switchKey: const ValueKey(morningNudgeKey),
                title: 'Morning Nudge',
                subtitle: 'Start-of-day priorities and focus plan.',
                value: morningNudgeEnabled,
                onChanged: onMorningNudgeChanged,
                palette: p,
              ),
              _HairlineDivider(palette: p),
              _ToggleTile(
                switchKey: const ValueKey(eveningNudgeKey),
                title: 'Evening Nudge',
                subtitle: 'Evening reminder for unfinished tasks.',
                value: eveningNudgeEnabled,
                onChanged: onEveningNudgeChanged,
                palette: p,
              ),
              _HairlineDivider(palette: p),
              _ToggleTile(
                switchKey: const ValueKey(taskRemindersKey),
                title: 'Task Reminders',
                subtitle: 'Alerts for scheduled and due tasks.',
                value: taskRemindersEnabled,
                onChanged: onTaskRemindersChanged,
                palette: p,
              ),
              _HairlineDivider(palette: p),
              _ToggleTile(
                switchKey: const ValueKey(quietHoursEnabledKey),
                title: 'Quiet Hours',
                subtitle: 'Mute non-urgent notifications overnight.',
                value: quietHoursEnabled,
                onChanged: onQuietHoursChanged,
                palette: p,
              ),
              _HairlineDivider(palette: p),
              _ActionTile(
                title: 'Quiet Hours Window',
                trailingText: quietHoursRangeLabel,
                palette: p,
                enabled: quietHoursEnabled,
                onTap: quietHoursEnabled ? onPickQuietHours : null,
              ),
            ],
          ),
          if (kIsWeb)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(
                'Local reminders are unavailable on web.',
                style: TextStyle(
                  color: p.muted,
                  fontSize: 12,
                  height: 1.3,
                ),
              ),
            ),
          if (hasInAppSoundSection) ...[
            const SizedBox(height: 20),
            _SectionLabel(label: 'IN-APP SOUNDS & CHIMES', palette: p),
            _SettingsCard(
              palette: p,
              children: _withDividers(p, [
                if (soundPack != null)
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Sound Pack',
                                style: TextStyle(
                                  color: p.ink,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (onPreviewSound != null)
                              OutlinedButton.icon(
                                key: const ValueKey('settings.sound.preview'),
                                onPressed: onPreviewSound,
                                icon: const Icon(
                                  Icons.volume_up_outlined,
                                  size: 16,
                                ),
                                label: const Text('Preview'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: p.ink,
                                  side: BorderSide(color: p.hairline),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  minimumSize: const Size(0, 32),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          soundPack!.description,
                          style: TextStyle(
                            color: p.muted,
                            fontSize: 12.5,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final pack in KeystoneSoundPack.values)
                              Builder(
                                builder: (context) {
                                  final gate = unlockIdForSoundPack(pack);
                                  final isLocked =
                                      gate != null &&
                                      !unlockedIds.contains(gate);
                                  final selected = pack == soundPack;
                                  return ChoiceChip(
                                    key: ValueKey(
                                      'settings.sound.pack.${pack.name}',
                                    ),
                                    avatar: isLocked
                                        ? Icon(
                                            Icons.lock_outline_rounded,
                                            size: 14,
                                            color: p.muted,
                                          )
                                        : null,
                                    label: Text(pack.displayName),
                                    selected: selected && !isLocked,
                                    onSelected: isLocked
                                        ? (onLockedSoundPackTap == null
                                              ? null
                                              : (_) =>
                                                    onLockedSoundPackTap!(pack))
                                        : (onSoundPackChanged == null
                                              ? null
                                              : (_) =>
                                                    onSoundPackChanged!(pack)),
                                    showCheckmark: false,
                                    selectedColor: p.ember,
                                    backgroundColor: p.elevated,
                                    side: BorderSide(
                                      color: selected && !isLocked
                                          ? p.ember
                                          : p.hairline,
                                    ),
                                    labelStyle: TextStyle(
                                      color: selected && !isLocked
                                          ? p.onEmber
                                          : (isLocked ? p.muted : p.ink),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                if (cueVolume != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Cue & Chime Volume',
                              style: TextStyle(
                                color: p.ink,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '${(cueVolume! * 100).round()}%',
                              style: TextStyle(color: p.muted, fontSize: 12),
                            ),
                          ],
                        ),
                        Slider(
                          value: cueVolume!.clamp(0.0, 1.0),
                          onChanged: (v) => onCueVolumeChanged?.call(v),
                        ),
                      ],
                    ),
                  ),
                if (taskAlertChimesEnabled != null)
                  _ToggleTile(
                    switchKey: const ValueKey('sound.task_alerts'),
                    title: 'Task Reminder Chimes',
                    subtitle:
                        'Play an in-app chime when a scheduled task is due (separate from OS notifications).',
                    value: taskAlertChimesEnabled!,
                    onChanged: (v) => onTaskAlertChimesChanged?.call(v),
                    palette: p,
                  ),
              ]),
            ),
          ],
          if (hasFocusAudioSection) ...[
            const SizedBox(height: 20),
            _SectionLabel(label: 'FOCUS AUDIO', palette: p),
            _SettingsCard(
              palette: p,
              children: _withDividers(p, [
                if (defaultAmbient != null)
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Focus Ambient',
                          style: TextStyle(
                            color: p.ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Default background soundscape for Focus sessions (separate from notifications).',
                          style: TextStyle(
                            color: p.muted,
                            fontSize: 12.5,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _SegmentedRow<KeystoneAmbient>(
                          palette: p,
                          selected: defaultAmbient!,
                          onSelected: (mode) =>
                              onDefaultAmbientChanged?.call(mode),
                          options: [
                            for (final mode in KeystoneAmbient.values)
                              _SegmentOption(
                                value: mode,
                                label: mode == KeystoneAmbient.brownNoise
                                    ? 'Brown'
                                    : mode.displayName,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                if (ambientVolume != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Ambient Volume',
                              style: TextStyle(
                                color: p.ink,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '${(ambientVolume! * 100).round()}%',
                              style: TextStyle(color: p.muted, fontSize: 12),
                            ),
                          ],
                        ),
                        Slider(
                          value: ambientVolume!.clamp(0.0, 1.0),
                          onChanged: (v) => onAmbientVolumeChanged?.call(v),
                        ),
                      ],
                    ),
                  ),
                if (autoStopAmbientOnPause != null)
                  _ToggleTile(
                    switchKey: const ValueKey('sound.auto_stop_on_pause'),
                    title: 'Auto-stop Ambient on Pause',
                    subtitle: 'Pause background soundscape when Focus pauses or ends.',
                    value: autoStopAmbientOnPause!,
                    onChanged: (v) => onAutoStopAmbientOnPauseChanged?.call(v),
                    palette: p,
                  ),
              ]),
            ),
          ],
          if (hasWorkspaceSection) ...[
            const SizedBox(height: 20),
            _SectionLabel(label: 'WORKSPACE & MODULES', palette: p),
            _SettingsCard(
              palette: p,
              children: _withDividers(p, [
                if (onOpenOptionalModules != null)
                  _ActionTile(
                    title: 'Optional Modules',
                    subtitle: 'Manage add-ons like Codeforces.',
                    palette: p,
                    onTap: onOpenOptionalModules,
                  ),
                if (onOpenFocusHistory != null)
                  _ActionTile(
                    title: 'Focus History',
                    subtitle: 'Review completed focus sessions.',
                    palette: p,
                    onTap: onOpenFocusHistory,
                  ),
                if (!kIsWeb && widgetTheme != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Home Widget Theme',
                          style: TextStyle(
                            color: p.ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _SegmentedRow<String>(
                          palette: p,
                          selected: widgetTheme!,
                          onSelected: (v) => onWidgetThemeChanged?.call(v),
                          options: const [
                            _SegmentOption(value: 'auto', label: 'Auto'),
                            _SegmentOption(value: 'oled', label: 'OLED'),
                            _SegmentOption(value: 'bone', label: 'Bone'),
                          ],
                        ),
                      ],
                    ),
                  ),
                if (onExportMarkdownCsv != null)
                  _ActionTile(
                    title: 'Export Markdown / CSV',
                    subtitle: 'Obsidian report, tasks CSV, or focus sessions CSV.',
                    palette: p,
                    onTap: onExportMarkdownCsv,
                  ),
                if (onOpenBackupRestore != null)
                  _ActionTile(
                    title: 'Backup & Restore',
                    subtitle: 'Export or restore local data.',
                    palette: p,
                    onTap: onOpenBackupRestore,
                  ),
                if (onOpenSyncSummary != null)
                  _ActionTile(
                    title: 'Sync Summary',
                    subtitle: 'Inspect device synchronization status.',
                    trailingBadge: pendingSyncCount > 0
                        ? '$pendingSyncCount pending'
                        : null,
                    palette: p,
                    onTap: onOpenSyncSummary,
                  ),
                if (onShowWelcomeCards != null)
                  _ActionTile(
                    title: 'Show Welcome Cards',
                    subtitle: 'Replay the getting-started tour.',
                    palette: p,
                    onTap: onShowWelcomeCards,
                  ),
              ]),
            ),
          ],
          const SizedBox(height: 20),
          _SectionLabel(label: 'ACCOUNT', palette: p),
          _SettingsCard(
            palette: p,
            children: _withDividers(p, [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            accountEmail != null && accountEmail!.isNotEmpty
                                ? accountEmail!
                                : 'Not signed in',
                            style: TextStyle(
                              color: p.ink,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            pendingSyncCount > 0
                                ? '$pendingSyncCount unsynced changes'
                                : 'All changes synced',
                            style: TextStyle(
                              color: pendingSyncCount > 0 ? p.ember : p.muted,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (onSignOut != null)
                _ActionTile(
                  title: 'Sign Out',
                  palette: p,
                  showChevron: false,
                  onTap: () => _handleSignOut(context, p),
                ),
              if (onDeleteAccount != null)
                _ActionTile(
                  title: 'Delete Account',
                  titleColor: p.ember,
                  palette: p,
                  showChevron: false,
                  onTap: () => _handleDeleteAccount(context, p),
                ),
            ]),
          ),
        ],
      ),
        ),
      ),
    );
  }

  List<Widget> _withDividers(_SettingsPalette p, List<Widget> items) {
    final result = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      if (i > 0) result.add(_HairlineDivider(palette: p));
      result.add(items[i]);
    }
    return result;
  }
}

class _SettingsPalette {
  const _SettingsPalette({
    required this.background,
    required this.surface,
    required this.elevated,
    required this.hairline,
    required this.ink,
    required this.muted,
    required this.ember,
    required this.onEmber,
  });

  final Color background;
  final Color surface;
  final Color elevated;
  final Color hairline;
  final Color ink;
  final Color muted;
  final Color ember;
  final Color onEmber;

  static const _SettingsPalette dark = _SettingsPalette(
    background: Color(0xFF0D0D0E),
    surface: Color(0xFF141416),
    elevated: Color(0xFF1A1A1D),
    hairline: Color(0xFF1E1E21),
    ink: Color(0xFFF2EFE9),
    muted: Color(0xFF8E8C88),
    ember: Color(0xFFF2EFE9),
    onEmber: Color(0xFF0D0D0E),
  );

  static const _SettingsPalette light = _SettingsPalette(
    background: Color(0xFFF6F3EE),
    surface: Color(0xFFFFFFFF),
    elevated: Color(0xFFF0ECE4),
    hairline: Color(0xFFE5E0D6),
    ink: Color(0xFF171614),
    muted: Color(0xFF6E6A63),
    ember: Color(0xFF171614),
    onEmber: Color(0xFFFFFFFF),
  );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label, required this.palette});

  final String label;
  final _SettingsPalette palette;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(
        label,
        style: TextStyle(
          color: palette.muted,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.4,
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.palette, required this.children});

  final _SettingsPalette palette;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.hairline),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

class _HairlineDivider extends StatelessWidget {
  const _HairlineDivider({required this.palette});

  final _SettingsPalette palette;

  @override
  Widget build(BuildContext context) {
    return Divider(height: 1, thickness: 1, color: palette.hairline);
  }
}

class _SegmentOption<T> {
  const _SegmentOption({required this.value, required this.label});

  final T value;
  final String label;
}

class _SegmentedRow<T> extends StatelessWidget {
  const _SegmentedRow({
    required this.palette,
    required this.selected,
    required this.onSelected,
    required this.options,
  });

  final _SettingsPalette palette;
  final T selected;
  final ValueChanged<T> onSelected;
  final List<_SegmentOption<T>> options;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.elevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.hairline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          children: [
            for (final option in options)
              Expanded(
                child: Material(
                  color: option.value == selected
                      ? palette.ember
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(7),
                    onTap: () => onSelected(option.value),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        option.label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: option.value == selected
                              ? palette.onEmber
                              : palette.ink,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ToggleTile extends StatelessWidget {
  const _ToggleTile({
    required this.switchKey,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    required this.palette,
  });

  final Key switchKey;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final _SettingsPalette palette;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: palette.muted,
                    fontSize: 12.5,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Switch(
            key: switchKey,
            value: value,
            onChanged: onChanged,
            activeThumbColor: palette.onEmber,
            activeTrackColor: palette.ember,
            inactiveThumbColor: palette.muted,
            inactiveTrackColor: palette.elevated,
            trackOutlineColor: WidgetStatePropertyAll<Color>(palette.hairline),
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.title,
    required this.palette,
    this.subtitle,
    this.trailingText,
    this.trailingBadge,
    this.titleColor,
    this.showChevron = true,
    this.enabled = true,
    this.onTap,
  });

  final String title;
  final _SettingsPalette palette;
  final String? subtitle;
  final String? trailingText;
  final String? trailingBadge;
  final Color? titleColor;
  final bool showChevron;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = enabled
        ? (titleColor ?? palette.ink)
        : palette.muted;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: effectiveColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          color: palette.muted,
                          fontSize: 12.5,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailingBadge != null) ...[
                const SizedBox(width: 8),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: palette.elevated,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: palette.hairline),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    child: Text(
                      trailingBadge!,
                      style: TextStyle(
                        color: palette.ember,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
              if (trailingText != null) ...[
                const SizedBox(width: 8),
                Text(
                  trailingText!,
                  style: TextStyle(
                    color: palette.muted,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              if (showChevron && onTap != null) ...[
                const SizedBox(width: 6),
                Icon(Icons.chevron_right, color: palette.muted, size: 18),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ConfirmDeleteDialog extends StatefulWidget {
  const _ConfirmDeleteDialog({required this.palette});

  final _SettingsPalette palette;

  @override
  State<_ConfirmDeleteDialog> createState() => _ConfirmDeleteDialogState();
}

class _ConfirmDeleteDialogState extends State<_ConfirmDeleteDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _canDelete = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    final matches = _controller.text.trim() == 'DELETE';
    if (matches != _canDelete) {
      setState(() => _canDelete = matches);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return AlertDialog(
      backgroundColor: p.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: p.hairline),
      ),
      title: Text(
        'Final Confirmation',
        style: TextStyle(color: p.ink, fontWeight: FontWeight.w700),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Type DELETE below to permanently delete your account.',
            style: TextStyle(color: p.muted, height: 1.4),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('settings.delete_confirm_input'),
            controller: _controller,
            autofocus: true,
            style: TextStyle(color: p.ink),
            decoration: InputDecoration(
              hintText: 'DELETE',
              hintStyle: TextStyle(color: p.muted),
              filled: true,
              fillColor: p.elevated,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: p.hairline),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: p.hairline),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: p.ember),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text('Cancel', style: TextStyle(color: p.muted)),
        ),
        FilledButton(
          onPressed: _canDelete ? () => Navigator.of(context).pop(true) : null,
          style: FilledButton.styleFrom(
            backgroundColor: p.ember,
            foregroundColor: p.onEmber,
            elevation: 0,
          ),
          child: const Text('Confirm Delete'),
        ),
      ],
    );
  }
}
