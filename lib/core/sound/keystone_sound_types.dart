/// Available synthesized sound packs for Keystone cues and alerts.
enum KeystoneSoundPack {
  glyphPulse(
    'Glyph Pulse',
    'Minimalist double-dot sine clicks and crisp pulses.',
  ),
  retro8Bit(
    'Retro 8-Bit',
    'Square-wave chiptune blips and short arpeggios.',
  ),
  analogClick(
    'Analog Click',
    'Mechanical detent snap paired with a warm bell.',
  ),
  crystalPing(
    'Crystal Ping',
    'Glassy harmonic bell overtones with delicate decay.',
  ),
  warmWood(
    'Warm Wood',
    'Soft marimba-like wooden percussive taps.',
  ),
  silent(
    'Silent',
    'Mute all synthesized sound cues and chimes.',
  );

  const KeystoneSoundPack(this.displayName, this.description);

  final String displayName;
  final String description;

  /// Parses a persisted enum name, falling back to [glyphPulse].
  static KeystoneSoundPack fromName(String? raw) {
    if (raw == null || raw.isEmpty) return KeystoneSoundPack.glyphPulse;
    return KeystoneSoundPack.values.firstWhere(
      (pack) => pack.name == raw,
      orElse: () => KeystoneSoundPack.glyphPulse,
    );
  }
}

/// Interactive audio cues emitted across Keystone.
enum KeystoneCue {
  taskDone,
  subtaskTick,
  timerStart,
  timerEnd,
  reminderChime,
  uiTap,
}

/// Continuous background soundscapes for Focus sessions.
enum KeystoneAmbient {
  off('Off'),
  clockTick('Clock Tick'),
  rain('Rain'),
  fireplace('Fireplace'),
  oceanWaves('Ocean Waves'),
  pinkNoise('Soft Breeze'),
  forestNight('Night Forest'),
  warmDrone('Deep Warmth'),
  softThunder('Distant Thunder'),
  tibetanBowl('Singing Bowl'),
  libraryHum('Library'),
  lofiVinyl('Vinyl Warmth'),
  brownNoise('Brown Noise'),
  staticNoise('Static');

  const KeystoneAmbient(this.displayName);

  final String displayName;

  /// Parses a persisted enum name, falling back to [off].
  static KeystoneAmbient fromName(String? raw) {
    if (raw == null || raw.isEmpty) return KeystoneAmbient.off;
    return KeystoneAmbient.values.firstWhere(
      (mode) => mode.name == raw,
      orElse: () => KeystoneAmbient.off,
    );
  }
}
