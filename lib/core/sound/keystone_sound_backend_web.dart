import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'keystone_sound_backend.dart';

/// Creates the Web Audio API backend for Chrome/Edge/Safari PWA playback.
KeystoneSoundBackend createSoundBackend() => _WebSoundBackend();

class _WebSoundBackend implements KeystoneSoundBackend {
  web.AudioContext? _context;
  web.AudioBufferSourceNode? _ambientSource;
  web.GainNode? _ambientGain;

  web.AudioContext? _ensureContext() {
    try {
      final existing = _context;
      if (existing != null) {
        if (existing.state == 'suspended') {
          existing.resume();
        }
        return existing;
      }
      final created = web.AudioContext();
      _context = created;
      if (created.state == 'suspended') {
        created.resume();
      }
      return created;
    } catch (_) {
      return null;
    }
  }

  Future<web.AudioBuffer?> _decode(
    web.AudioContext ctx,
    Uint8List wavBytes,
  ) async {
    try {
      // Copy into an isolated JS ArrayBuffer so byteOffset/view slices are safe.
      final copy = Uint8List.fromList(wavBytes);
      final jsArrayBuffer = copy.buffer.toJS;
      return await ctx.decodeAudioData(jsArrayBuffer).toDart;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> playWav(Uint8List wavBytes, {double volume = 1.0}) async {
    if (wavBytes.isEmpty) return;
    try {
      final ctx = _ensureContext();
      if (ctx == null) return;
      final buffer = await _decode(ctx, wavBytes);
      if (buffer == null) return;

      final source = ctx.createBufferSource();
      source.buffer = buffer;

      final gain = ctx.createGain();
      gain.gain.value = volume.clamp(0.0, 1.0);

      source.connect(gain);
      gain.connect(ctx.destination);
      source.start();
    } catch (_) {
      // Ignore autoplay / Web Audio restrictions so UI never breaks.
    }
  }

  @override
  Future<void> startAmbientLoop(
    Uint8List wavBytes, {
    double volume = 0.25,
  }) async {
    stopAmbient();
    if (wavBytes.isEmpty) return;
    try {
      final ctx = _ensureContext();
      if (ctx == null) return;
      final buffer = await _decode(ctx, wavBytes);
      if (buffer == null) return;

      final source = ctx.createBufferSource();
      source.buffer = buffer;
      source.loop = true;

      final gain = ctx.createGain();
      gain.gain.value = volume.clamp(0.0, 1.0);

      source.connect(gain);
      gain.connect(ctx.destination);
      source.start();

      _ambientSource = source;
      _ambientGain = gain;
    } catch (_) {
      stopAmbient();
    }
  }

  @override
  void stopAmbient() {
    try {
      _ambientSource?.stop();
    } catch (_) {}
    try {
      _ambientSource?.disconnect();
    } catch (_) {}
    try {
      _ambientGain?.disconnect();
    } catch (_) {}
    _ambientSource = null;
    _ambientGain = null;
  }

  @override
  void dispose() {
    stopAmbient();
    try {
      _context?.close();
    } catch (_) {}
    _context = null;
  }
}
