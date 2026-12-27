import 'package:flutter/services.dart';

import 'keystone_sound_backend.dart';

/// Creates the native/non-web sound backend fallback.
KeystoneSoundBackend createSoundBackend() => _StubSoundBackend();

class _StubSoundBackend implements KeystoneSoundBackend {
  @override
  Future<void> playWav(Uint8List wavBytes, {double volume = 1.0}) async {
    if (wavBytes.isEmpty) return;
    try {
      await SystemSound.play(SystemSoundType.click);
    } catch (_) {}
    try {
      await HapticFeedback.selectionClick();
    } catch (_) {}
  }

  @override
  Future<void> startAmbientLoop(
    Uint8List wavBytes, {
    double volume = 0.25,
  }) async {
    // Native platforms without a PCM player safely no-op.
  }

  @override
  void stopAmbient() {}

  @override
  void dispose() {}
}
