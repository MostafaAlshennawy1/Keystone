import 'dart:typed_data';

/// Platform audio playback backend for synthesized Keystone WAV buffers.
abstract class KeystoneSoundBackend {
  /// Plays a short cue WAV once.
  Future<void> playWav(Uint8List wavBytes, {double volume = 1.0});

  /// Starts looping an ambient WAV buffer continuously.
  Future<void> startAmbientLoop(Uint8List wavBytes, {double volume = 0.25});

  /// Stops any currently playing ambient loop.
  void stopAmbient();

  /// Releases platform audio resources.
  void dispose();
}
