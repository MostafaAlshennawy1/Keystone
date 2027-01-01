import 'dart:math' as math;
import 'dart:typed_data';

import 'keystone_sound_types.dart';

/// Sample rate used for all synthesized mono 16-bit PCM WAV buffers.
const int kKeystoneSampleRate = 22050;

/// Synthesizes a short sound cue as a valid 16-bit mono PCM WAV buffer.
///
/// Returns an empty [Uint8List] when [pack] is [KeystoneSoundPack.silent].
Uint8List synthesizeCue(KeystoneSoundPack pack, KeystoneCue cue) {
  if (pack == KeystoneSoundPack.silent) {
    return Uint8List(0);
  }

  final samples = switch (pack) {
    KeystoneSoundPack.glyphPulse => _synthGlyphPulse(cue),
    KeystoneSoundPack.retro8Bit => _synthRetro8Bit(cue),
    KeystoneSoundPack.analogClick => _synthAnalogClick(cue),
    KeystoneSoundPack.crystalPing => _synthCrystalPing(cue),
    KeystoneSoundPack.warmWood => _synthWarmWood(cue),
    KeystoneSoundPack.silent => const <double>[],
  };

  return _encodeWav16Mono(samples, sampleRate: kKeystoneSampleRate);
}

/// Synthesizes a seamless looping ambient soundscape as a 16-bit mono PCM WAV.
///
/// Returns an empty [Uint8List] when [mode] is [KeystoneAmbient.off].
Uint8List synthesizeAmbientLoop(KeystoneAmbient mode, {int seconds = 4}) {
  if (mode == KeystoneAmbient.off || seconds <= 0) {
    return Uint8List(0);
  }

  final totalSamples = seconds * kKeystoneSampleRate;
  final samples = Float64List(totalSamples);
  final rng = math.Random(42 + mode.index * 97);

  switch (mode) {
    case KeystoneAmbient.off:
      return Uint8List(0);
    case KeystoneAmbient.clockTick:
      _fillClockTick(samples, rng);
    case KeystoneAmbient.rain:
      _fillRain(samples, rng);
    case KeystoneAmbient.fireplace:
      _fillFireplace(samples, rng);
    case KeystoneAmbient.oceanWaves:
      _fillOceanWaves(samples, rng);
    case KeystoneAmbient.pinkNoise:
      _fillPinkNoise(samples, rng);
    case KeystoneAmbient.forestNight:
      _fillForestNight(samples, rng);
    case KeystoneAmbient.warmDrone:
      _fillWarmDrone(samples);
    case KeystoneAmbient.softThunder:
      _fillSoftThunder(samples, rng);
    case KeystoneAmbient.tibetanBowl:
      _fillTibetanBowl(samples);
    case KeystoneAmbient.libraryHum:
      _fillLibraryHum(samples, rng);
    case KeystoneAmbient.lofiVinyl:
      _fillLofiVinyl(samples, rng);
    case KeystoneAmbient.brownNoise:
      _fillBrownNoise(samples, rng);
    case KeystoneAmbient.staticNoise:
      _fillStaticNoise(samples, rng);
  }

  // Crossfade continuous soundscapes so looping produces no click.
  // Skip crossfade for clockTick because each 1 Hz beat already decays to
  // silence well before the loop boundary (preserves exact timing & transient).
  if (mode != KeystoneAmbient.clockTick) {
    final fadeSamples = math.min(totalSamples ~/ 10, kKeystoneSampleRate ~/ 4);
    for (var i = 0; i < fadeSamples; i++) {
      final t = i / fadeSamples;
      final tailIndex = totalSamples - fadeSamples + i;
      samples[tailIndex] = samples[tailIndex] * (1.0 - t) + samples[i] * t;
    }
  }

  return _encodeWav16Mono(samples, sampleRate: kKeystoneSampleRate);
}

// ---------------------------------------------------------------------------
// Cue packs
// ---------------------------------------------------------------------------

Float64List _synthGlyphPulse(KeystoneCue cue) {
  switch (cue) {
    case KeystoneCue.taskDone:
      return _renderEvents(0.28, [
        _dotPulse(0.00, 1046.5, 0.045, 0.55),
        _dotPulse(0.075, 1396.9, 0.055, 0.65),
        _dotPulse(0.155, 1760.0, 0.075, 0.50),
      ]);
    case KeystoneCue.subtaskTick:
      return _renderEvents(0.09, [
        _dotPulse(0.00, 1320.0, 0.032, 0.45),
        _dotPulse(0.042, 1660.0, 0.025, 0.25),
      ]);
    case KeystoneCue.timerStart:
      return _renderEvents(0.24, [
        _dotPulse(0.00, 784.0, 0.05, 0.48),
        _dotPulse(0.09, 1174.7, 0.085, 0.58),
      ]);
    case KeystoneCue.timerEnd:
      return _renderEvents(0.46, [
        _dotPulse(0.00, 1318.5, 0.07, 0.55),
        _dotPulse(0.11, 987.8, 0.07, 0.50),
        _dotPulse(0.22, 659.3, 0.16, 0.52),
      ]);
    case KeystoneCue.reminderChime:
      return _renderEvents(0.48, [
        _dotPulse(0.00, 1174.7, 0.055, 0.62),
        _dotPulse(0.09, 1760.0, 0.06, 0.58),
        _dotPulse(0.22, 1174.7, 0.055, 0.52),
        _dotPulse(0.31, 1760.0, 0.09, 0.60),
      ]);
    case KeystoneCue.uiTap:
      return _renderEvents(0.045, [
        _dotPulse(0.00, 1480.0, 0.024, 0.30),
      ]);
  }
}

Float64List _synthRetro8Bit(KeystoneCue cue) {
  switch (cue) {
    case KeystoneCue.taskDone:
      return _renderEvents(0.30, [
        _squareNote(0.00, 523.25, 0.065, 0.26),
        _squareNote(0.065, 659.25, 0.065, 0.26),
        _squareNote(0.13, 783.99, 0.065, 0.26),
        _squareNote(0.195, 1046.50, 0.095, 0.28),
      ]);
    case KeystoneCue.subtaskTick:
      return _renderEvents(0.10, [
        _squareNote(0.00, 880.0, 0.04, 0.22),
        _squareNote(0.04, 1320.0, 0.045, 0.20),
      ]);
    case KeystoneCue.timerStart:
      return _renderEvents(0.24, [
        _squareNote(0.00, 440.0, 0.07, 0.24),
        _squareNote(0.08, 659.25, 0.07, 0.24),
        _squareNote(0.16, 880.0, 0.07, 0.24),
      ]);
    case KeystoneCue.timerEnd:
      return _renderEvents(0.42, [
        _squareNote(0.00, 880.0, 0.09, 0.26),
        _squareNote(0.10, 783.99, 0.09, 0.24),
        _squareNote(0.20, 659.25, 0.09, 0.22),
        _squareNote(0.30, 523.25, 0.11, 0.25),
      ]);
    case KeystoneCue.reminderChime:
      return _renderEvents(0.44, [
        _squareNote(0.00, 783.99, 0.075, 0.26),
        _squareNote(0.09, 1046.5, 0.075, 0.26),
        _squareNote(0.20, 783.99, 0.075, 0.26),
        _squareNote(0.29, 1318.5, 0.12, 0.28),
      ]);
    case KeystoneCue.uiTap:
      return _renderEvents(0.05, [
        _squareNote(0.00, 987.77, 0.032, 0.18),
      ]);
  }
}

Float64List _synthAnalogClick(KeystoneCue cue) {
  switch (cue) {
    case KeystoneCue.taskDone:
      return _renderEvents(0.38, [
        _detentClick(0.00, 0.50),
        _warmBell(0.015, 659.25, 0.28, 0.42),
        _warmBell(0.09, 987.77, 0.26, 0.34),
      ]);
    case KeystoneCue.subtaskTick:
      return _renderEvents(0.12, [
        _detentClick(0.00, 0.55),
        _warmBell(0.008, 1046.5, 0.08, 0.22),
      ]);
    case KeystoneCue.timerStart:
      return _renderEvents(0.28, [
        _detentClick(0.00, 0.48),
        _warmBell(0.018, 523.25, 0.22, 0.38),
      ]);
    case KeystoneCue.timerEnd:
      return _renderEvents(0.54, [
        _detentClick(0.00, 0.42),
        _warmBell(0.01, 783.99, 0.42, 0.42),
        _warmBell(0.16, 523.25, 0.36, 0.36),
      ]);
    case KeystoneCue.reminderChime:
      return _renderEvents(0.56, [
        _detentClick(0.00, 0.45),
        _warmBell(0.015, 698.46, 0.26, 0.40),
        _detentClick(0.20, 0.42),
        _warmBell(0.215, 932.33, 0.32, 0.42),
      ]);
    case KeystoneCue.uiTap:
      return _renderEvents(0.04, [
        _detentClick(0.00, 0.42),
      ]);
  }
}

Float64List _synthCrystalPing(KeystoneCue cue) {
  switch (cue) {
    case KeystoneCue.taskDone:
      return _renderEvents(0.45, [
        _crystalTone(0.00, 1046.5, 0.30, 0.36),
        _crystalTone(0.08, 1567.98, 0.34, 0.32),
      ]);
    case KeystoneCue.subtaskTick:
      return _renderEvents(0.16, [
        _crystalTone(0.00, 1760.0, 0.13, 0.28),
      ]);
    case KeystoneCue.timerStart:
      return _renderEvents(0.36, [
        _crystalTone(0.00, 880.0, 0.32, 0.34),
      ]);
    case KeystoneCue.timerEnd:
      return _renderEvents(0.62, [
        _crystalTone(0.00, 1318.51, 0.40, 0.34),
        _crystalTone(0.14, 987.77, 0.44, 0.32),
      ]);
    case KeystoneCue.reminderChime:
      return _renderEvents(0.60, [
        _crystalTone(0.00, 1174.66, 0.30, 0.34),
        _crystalTone(0.12, 1567.98, 0.30, 0.32),
        _crystalTone(0.26, 2093.0, 0.32, 0.28),
      ]);
    case KeystoneCue.uiTap:
      return _renderEvents(0.08, [
        _crystalTone(0.00, 2349.32, 0.06, 0.20),
      ]);
  }
}

Float64List _synthWarmWood(KeystoneCue cue) {
  switch (cue) {
    case KeystoneCue.taskDone:
      return _renderEvents(0.30, [
        _woodTap(0.00, 392.0, 0.14, 0.52),
        _woodTap(0.085, 523.25, 0.18, 0.56),
      ]);
    case KeystoneCue.subtaskTick:
      return _renderEvents(0.12, [
        _woodTap(0.00, 587.33, 0.09, 0.44),
      ]);
    case KeystoneCue.timerStart:
      return _renderEvents(0.24, [
        _woodTap(0.00, 329.63, 0.12, 0.48),
        _woodTap(0.075, 440.0, 0.14, 0.50),
      ]);
    case KeystoneCue.timerEnd:
      return _renderEvents(0.44, [
        _woodTap(0.00, 523.25, 0.14, 0.52),
        _woodTap(0.11, 392.0, 0.14, 0.48),
        _woodTap(0.22, 261.63, 0.19, 0.54),
      ]);
    case KeystoneCue.reminderChime:
      return _renderEvents(0.46, [
        _woodTap(0.00, 440.0, 0.14, 0.50),
        _woodTap(0.12, 554.37, 0.14, 0.52),
        _woodTap(0.24, 659.25, 0.18, 0.55),
      ]);
    case KeystoneCue.uiTap:
      return _renderEvents(0.07, [
        _woodTap(0.00, 493.88, 0.055, 0.34),
      ]);
  }
}

// ---------------------------------------------------------------------------
// Voice builders
// ---------------------------------------------------------------------------

typedef _Event = ({double start, double duration, double Function(double t) fn});

Float64List _renderEvents(double totalSeconds, List<_Event> events) {
  final count = (totalSeconds * kKeystoneSampleRate).ceil();
  final buffer = Float64List(count);
  for (final e in events) {
    final startIdx = (e.start * kKeystoneSampleRate).round();
    final len = (e.duration * kKeystoneSampleRate).round();
    for (var i = 0; i < len; i++) {
      final idx = startIdx + i;
      if (idx < 0 || idx >= count) continue;
      final t = i / kKeystoneSampleRate;
      buffer[idx] += e.fn(t);
    }
  }
  return buffer;
}

_Event _dotPulse(double start, double freq, double duration, double amp) {
  return (
    start: start,
    duration: duration,
    fn: (t) {
      final progress = (t / duration).clamp(0.0, 1.0);
      final env = math.min(1.0, t / 0.002) * math.exp(-progress * 6.5);
      final chirp = freq * (1.0 + 0.08 * math.exp(-progress * 10.0));
      final phase = 2 * math.pi * chirp * t;
      return amp * env * math.sin(phase);
    },
  );
}

_Event _squareNote(double start, double freq, double duration, double amp) {
  return (
    start: start,
    duration: duration,
    fn: (t) {
      final progress = (t / duration).clamp(0.0, 1.0);
      final attack = math.min(1.0, t / 0.003);
      final release = progress > 0.78 ? (1.0 - progress) / 0.22 : 1.0;
      final sq = math.sin(2 * math.pi * freq * t) >= 0 ? 1.0 : -1.0;
      return amp * attack * release * sq;
    },
  );
}

_Event _detentClick(double start, double amp) {
  const duration = 0.018;
  final rng = math.Random(1337);
  return (
    start: start,
    duration: duration,
    fn: (t) {
      final env = math.exp(-t / 0.0035);
      final snap = math.sin(2 * math.pi * 2400.0 * t) * 0.55;
      final grain = (rng.nextDouble() * 2.0 - 1.0) * 0.45;
      return amp * env * (snap + grain);
    },
  );
}

_Event _warmBell(double start, double freq, double duration, double amp) {
  return (
    start: start,
    duration: duration,
    fn: (t) {
      final env = math.min(1.0, t / 0.004) * math.exp(-t / (duration * 0.36));
      final f1 = math.sin(2 * math.pi * freq * t);
      final f2 = math.sin(2 * math.pi * freq * 2.0 * t) * 0.22 * math.exp(-t / 0.07);
      return amp * env * (f1 + f2);
    },
  );
}

_Event _crystalTone(double start, double freq, double duration, double amp) {
  return (
    start: start,
    duration: duration,
    fn: (t) {
      final env = math.min(1.0, t / 0.003) * math.exp(-t / (duration * 0.38));
      final h1 = math.sin(2 * math.pi * freq * t);
      final h2 = math.sin(2 * math.pi * freq * 2.756 * t) * 0.30 * math.exp(-t / 0.09);
      final h3 = math.sin(2 * math.pi * freq * 5.404 * t) * 0.12 * math.exp(-t / 0.045);
      return amp * env * (h1 + h2 + h3);
    },
  );
}

_Event _woodTap(double start, double freq, double duration, double amp) {
  return (
    start: start,
    duration: duration,
    fn: (t) {
      final env = math.min(1.0, t / 0.0025) * math.exp(-t / (duration * 0.24));
      final body = math.sin(2 * math.pi * freq * t);
      final overtone =
          math.sin(2 * math.pi * freq * 3.92 * t) * 0.36 * math.exp(-t / 0.016);
      return amp * env * (body + overtone);
    },
  );
}

// ---------------------------------------------------------------------------
// Ambient generators
// ---------------------------------------------------------------------------

void _fillRain(Float64List out, math.Random rng) {
  var lp = 0.0;
  var prev = 0.0;
  var dropPhase = 0.0;
  var dropAmp = 0.0;
  var dropFreq = 1800.0;

  for (var i = 0; i < out.length; i++) {
    final white = rng.nextDouble() * 2.0 - 1.0;
    // Gentle low-pass + subtle high-pass to mimic soft rainfall patter.
    lp += 0.18 * (white - lp);
    final hiss = lp - 0.65 * prev;
    prev = lp;

    if (rng.nextInt(1400) == 0) {
      dropAmp = 0.08 + rng.nextDouble() * 0.08;
      dropFreq = 1100.0 + rng.nextDouble() * 1400.0;
      dropPhase = 0.0;
    }
    var droplet = 0.0;
    if (dropAmp > 0.001) {
      droplet = math.sin(dropPhase) * dropAmp;
      dropPhase += 2 * math.pi * dropFreq / kKeystoneSampleRate;
      dropAmp *= 0.992;
    }

    final swell = 0.85 + 0.15 * math.sin(2 * math.pi * i / out.length);
    out[i] = (hiss * 0.42 + droplet) * swell;
  }
}

void _fillBrownNoise(Float64List out, math.Random rng) {
  var acc = 0.0;
  var maxAbs = 0.0001;
  for (var i = 0; i < out.length; i++) {
    final white = rng.nextDouble() * 2.0 - 1.0;
    acc = (acc + 0.04 * white) * 0.995;
    out[i] = acc;
    final absVal = acc.abs();
    if (absVal > maxAbs) maxAbs = absVal;
  }
  final scale = 0.35 / maxAbs;
  for (var i = 0; i < out.length; i++) {
    out[i] *= scale;
  }
}

void _fillStaticNoise(Float64List out, math.Random rng) {
  var b0 = 0.0;
  var b1 = 0.0;
  for (var i = 0; i < out.length; i++) {
    final white = rng.nextDouble() * 2.0 - 1.0;
    b0 = 0.72 * b0 + 0.28 * white;
    b1 = 0.35 * b1 + 0.65 * (white - b0);
    out[i] = (b0 * 0.14 + b1 * 0.12);
  }
}

/// Mechanical wooden/brass clock ticking at exact 1 Hz (alternating tick/tock).
void _fillClockTick(Float64List out, math.Random rng) {
  final totalSeconds = out.length ~/ kKeystoneSampleRate;
  for (var beat = 0; beat < totalSeconds; beat++) {
    final isTick = beat.isEven;
    final startIdx = beat * kKeystoneSampleRate;
    final clickFreq = isTick ? 2350.0 : 1920.0;
    final bodyFreq = isTick ? 980.0 : 840.0;
    final amp = isTick ? 0.48 : 0.40;
    final len = (0.065 * kKeystoneSampleRate).round();

    for (var i = 0; i < len; i++) {
      final idx = startIdx + i;
      if (idx >= out.length) break;
      final t = i / kKeystoneSampleRate;
      final snapEnv = math.exp(-t / 0.0028);
      final bodyEnv = math.exp(-t / 0.011);
      final woodEnv = math.exp(-t / 0.019);
      final snap = (rng.nextDouble() * 2.0 - 1.0) * 0.35 * snapEnv;
      final brass = math.sin(2 * math.pi * clickFreq * t) * 0.45 * bodyEnv;
      final wood = math.sin(2 * math.pi * bodyFreq * t) * 0.40 * woodEnv;
      out[idx] += amp * (snap + brass + wood);
    }
  }
}

/// Cozy hearth: warm low ember rumble with soft random wood pops & crackles.
void _fillFireplace(Float64List out, math.Random rng) {
  var rumble = 0.0;
  var crackleEnv = 0.0;
  var crackleFreq = 1800.0;
  var cracklePhase = 0.0;
  var popEnv = 0.0;
  var popPhase = 0.0;
  var popFreq = 260.0;

  for (var i = 0; i < out.length; i++) {
    final white = rng.nextDouble() * 2.0 - 1.0;
    // Deep cozy low-pass rumble (fire draft).
    rumble = 0.988 * rumble + 0.012 * white;

    if (rng.nextInt(1900) == 0) {
      crackleEnv = 0.16 + rng.nextDouble() * 0.18;
      crackleFreq = 1400.0 + rng.nextDouble() * 2200.0;
      cracklePhase = 0.0;
    }
    var crackle = 0.0;
    if (crackleEnv > 0.002) {
      crackle =
          (math.sin(cracklePhase) * 0.6 + white * 0.4) * crackleEnv;
      cracklePhase += 2 * math.pi * crackleFreq / kKeystoneSampleRate;
      crackleEnv *= 0.978;
    }

    if (rng.nextInt(14000) == 0) {
      popEnv = 0.28 + rng.nextDouble() * 0.18;
      popFreq = 180.0 + rng.nextDouble() * 140.0;
      popPhase = 0.0;
    }
    var pop = 0.0;
    if (popEnv > 0.002) {
      pop = math.sin(popPhase) * popEnv;
      popPhase += 2 * math.pi * popFreq / kKeystoneSampleRate;
      popEnv *= 0.991;
    }

    out[i] = rumble * 1.45 + crackle + pop;
  }
}

/// Slow rhythmic ocean surf rolling in and receding gently across the loop.
void _fillOceanWaves(Float64List out, math.Random rng) {
  var lp = 0.0;
  var foam = 0.0;
  for (var i = 0; i < out.length; i++) {
    final white = rng.nextDouble() * 2.0 - 1.0;
    final phase = 2 * math.pi * i / out.length;
    final wave = math.pow(0.5 + 0.5 * math.sin(phase - math.pi / 2), 1.8)
        .toDouble();

    final cutoff = 0.015 + 0.085 * wave;
    lp += cutoff * (white - lp);
    foam = 0.88 * foam + 0.12 * (white - lp);
    out[i] = (lp * 0.95 + foam * 0.16 * wave) * (0.28 + 0.72 * wave);
  }
}

/// Warm balanced 1/f pink noise (Paul Kellet's filter) — soft, airy breeze.
void _fillPinkNoise(Float64List out, math.Random rng) {
  var b0 = 0.0, b1 = 0.0, b2 = 0.0, b3 = 0.0, b4 = 0.0, b5 = 0.0, b6 = 0.0;
  var lp = 0.0;
  for (var i = 0; i < out.length; i++) {
    final white = rng.nextDouble() * 2.0 - 1.0;
    b0 = 0.99886 * b0 + white * 0.0555179;
    b1 = 0.99332 * b1 + white * 0.0750759;
    b2 = 0.96900 * b2 + white * 0.1538520;
    b3 = 0.86650 * b3 + white * 0.3104856;
    b4 = 0.55000 * b4 + white * 0.5329522;
    b5 = -0.7616 * b5 - white * 0.0168980;
    final pink = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + white * 0.5362) * 0.045;
    b6 = white * 0.115926;
    // Gentle breeze swell + slight warmth roll-off.
    lp += 0.25 * (pink - lp);
    final swell = 0.82 + 0.18 * math.sin(2 * math.pi * i / out.length);
    out[i] = lp * swell;
  }
}

/// Calm night forest air with distant soft cricket trills.
void _fillForestNight(Float64List out, math.Random rng) {
  var breeze = 0.0;
  for (var i = 0; i < out.length; i++) {
    final t = i / kKeystoneSampleRate;
    final white = rng.nextDouble() * 2.0 - 1.0;
    breeze = 0.985 * breeze + 0.015 * white;

    // Gentle distant cricket trill (soft sine bursts, low amplitude).
    final chirpGate = math.pow(
      math.max(0.0, math.sin(2 * math.pi * 0.5 * t)),
      8,
    ).toDouble();
    final pulse = 0.5 + 0.5 * math.sin(2 * math.pi * 24.0 * t);
    final cricket =
        math.sin(2 * math.pi * 3650.0 * t) * 0.032 * chirpGate * pulse;

    out[i] = breeze * 0.95 + cricket;
  }
}

/// Ultra-calming lo-fi harmonic pad (A2 + E3 + A3 with slow breathing LFO).
void _fillWarmDrone(Float64List out) {
  for (var i = 0; i < out.length; i++) {
    final frac = i / out.length;
    final t = i / kKeystoneSampleRate;
    // Integer-multiple frequencies for seamless looping over 4s.
    final breathe = 0.78 + 0.22 * math.sin(2 * math.pi * frac);
    final f1 = math.sin(2 * math.pi * 110.0 * t) * 0.16;
    final f2 = math.sin(2 * math.pi * 165.0 * t) * 0.10;
    final f3 = math.sin(2 * math.pi * 220.0 * t) * 0.06;
    out[i] = (f1 + f2 + f3) * breathe;
  }
}

/// Gentle rain paired with a warm, low distant rolling thunder swell.
void _fillSoftThunder(Float64List out, math.Random rng) {
  _fillRain(out, rng);
  var rumble = 0.0;
  for (var i = 0; i < out.length; i++) {
    final frac = i / out.length;
    final white = rng.nextDouble() * 2.0 - 1.0;
    rumble = 0.992 * rumble + 0.008 * white;
    // Soft rolling swell peaking gently around 55% through the loop.
    final env = math.pow(
      math.max(0.0, math.sin(math.pi * ((frac - 0.15).clamp(0.0, 1.0)))),
      3.0,
    ).toDouble();
    out[i] = out[i] * 0.65 + rumble * 2.4 * (0.2 + 0.8 * env);
  }
}

/// Calm meditative Tibetan singing bowl with integer-cycle shimmering harmonics.
void _fillTibetanBowl(Float64List out) {
  for (var i = 0; i < out.length; i++) {
    final frac = i / out.length;
    final t = i / kKeystoneSampleRate;
    final shimmer = 0.78 + 0.22 * math.sin(2 * math.pi * 2 * frac);
    final swell = 0.70 + 0.30 * math.sin(2 * math.pi * frac);
    final f1 = math.sin(2 * math.pi * 174.0 * t) * 0.16;
    final f2 = math.sin(2 * math.pi * 348.0 * t) * 0.08 * shimmer;
    final f3 = math.sin(2 * math.pi * 522.0 * t) * 0.04;
    out[i] = (f1 + f2 + f3) * swell;
  }
}

/// Quiet library room tone with subtle soft page-turn rustles.
void _fillLibraryHum(Float64List out, math.Random rng) {
  var tone = 0.0;
  var rustleEnv = 0.0;
  var rustleLp = 0.0;
  for (var i = 0; i < out.length; i++) {
    final white = rng.nextDouble() * 2.0 - 1.0;
    tone = 0.975 * tone + 0.025 * white;

    if (rng.nextInt(32000) == 0) {
      rustleEnv = 0.08 + rng.nextDouble() * 0.06;
    }
    var rustle = 0.0;
    if (rustleEnv > 0.001) {
      rustleLp = 0.68 * rustleLp + 0.32 * white;
      rustle = (white - rustleLp) * rustleEnv;
      rustleEnv *= 0.9992;
    }
    out[i] = tone * 0.75 + rustle;
  }
}

/// Cozy analog vinyl warmth: gentle dust ticks and soft low-passed floor hiss.
void _fillLofiVinyl(Float64List out, math.Random rng) {
  var hiss = 0.0;
  var hum = 0.0;
  var tickEnv = 0.0;
  for (var i = 0; i < out.length; i++) {
    final t = i / kKeystoneSampleRate;
    final white = rng.nextDouble() * 2.0 - 1.0;
    hiss = 0.92 * hiss + 0.08 * white;
    hum = math.sin(2 * math.pi * 55.0 * t) * 0.018;

    if (rng.nextInt(2600) == 0) {
      tickEnv = 0.09 + rng.nextDouble() * 0.14;
    }
    final tick = tickEnv > 0.002 ? white * tickEnv : 0.0;
    tickEnv *= 0.88;

    out[i] = hiss * 0.24 + hum + tick;
  }
}

// ---------------------------------------------------------------------------
// RIFF/WAVE 16-bit mono PCM encoder
// ---------------------------------------------------------------------------

Uint8List _encodeWav16Mono(
  List<double> samples, {
  required int sampleRate,
}) {
  const numChannels = 1;
  const bitsPerSample = 16;
  const blockAlign = numChannels * (bitsPerSample ~/ 8);
  final byteRate = sampleRate * blockAlign;
  final dataSize = samples.length * blockAlign;
  final fileSize = 36 + dataSize;

  final byteData = ByteData(44 + dataSize);
  // "RIFF"
  byteData.setUint8(0, 0x52);
  byteData.setUint8(1, 0x49);
  byteData.setUint8(2, 0x46);
  byteData.setUint8(3, 0x46);
  byteData.setUint32(4, fileSize, Endian.little);
  // "WAVE"
  byteData.setUint8(8, 0x57);
  byteData.setUint8(9, 0x41);
  byteData.setUint8(10, 0x56);
  byteData.setUint8(11, 0x45);
  // "fmt "
  byteData.setUint8(12, 0x66);
  byteData.setUint8(13, 0x6D);
  byteData.setUint8(14, 0x74);
  byteData.setUint8(15, 0x20);
  byteData.setUint32(16, 16, Endian.little); // PCM chunk size
  byteData.setUint16(20, 1, Endian.little); // PCM format
  byteData.setUint16(22, numChannels, Endian.little);
  byteData.setUint32(24, sampleRate, Endian.little);
  byteData.setUint32(28, byteRate, Endian.little);
  byteData.setUint16(32, blockAlign, Endian.little);
  byteData.setUint16(34, bitsPerSample, Endian.little);
  // "data"
  byteData.setUint8(36, 0x64);
  byteData.setUint8(37, 0x61);
  byteData.setUint8(38, 0x74);
  byteData.setUint8(39, 0x61);
  byteData.setUint32(40, dataSize, Endian.little);

  for (var i = 0; i < samples.length; i++) {
    final clamped = samples[i].clamp(-1.0, 1.0);
    final pcm = (clamped * 32767.0).round().clamp(-32768, 32767);
    byteData.setInt16(44 + i * 2, pcm, Endian.little);
  }

  return byteData.buffer.asUint8List();
}
