import 'dart:async';

import 'package:flutter/services.dart';

import 'keystone_sound_backend.dart';

/// Creates the native Android sound backend (powered by `AudioTrack` via
/// `MethodChannel('keystone/sound')`). On unsupported desktop/test hosts,
/// `MissingPluginException` is safely ignored.
KeystoneSoundBackend createSoundBackend() => _NativeChannelSoundBackend();

class _NativeChannelSoundBackend implements KeystoneSoundBackend {
  static const MethodChannel _channel = MethodChannel('keystone/sound');

  @override
  Future<void> playWav(Uint8List wavBytes, {double volume = 1.0}) async {
    if (wavBytes.isEmpty) return;
    try {
      await _channel.invokeMethod<void>('playWav', {
        'bytes': wavBytes,
        'volume': volume,
      });
    } on MissingPluginException {
      // Safe no-op in unit tests / unsupported platforms.
    } on PlatformException {
      // Ignore transient audio-device failures.
    }
  }

  @override
  Future<void> startAmbientLoop(
    Uint8List wavBytes, {
    double volume = 0.25,
  }) async {
    if (wavBytes.isEmpty) return;
    try {
      await _channel.invokeMethod<void>('startAmbientLoop', {
        'bytes': wavBytes,
        'volume': volume,
      });
    } on MissingPluginException {
      // Safe no-op in unit tests / unsupported platforms.
    } on PlatformException {
      // Ignore transient audio-device failures.
    }
  }

  @override
  void stopAmbient() {
    unawaited(
      _channel
          .invokeMethod<void>('stopAmbient')
          .catchError((Object _) {}),
    );
  }

  @override
  void dispose() {
    stopAmbient();
  }
}
