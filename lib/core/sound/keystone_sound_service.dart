import 'package:flutter/foundation.dart' show debugPrint;
import 'dart:typed_data';

import '../database/local_database.dart';
import 'keystone_sound_backend.dart';
import 'keystone_sound_backend_stub.dart'
    if (dart.library.js_interop) 'keystone_sound_backend_web.dart';
import 'keystone_sound_synth.dart';
import 'keystone_sound_types.dart';

/// App-wide sound cue and ambient soundscape service backed by [LocalDatabase].
class KeystoneSoundService {
  KeystoneSoundService({
    LocalDatabase? localDatabase,
    KeystoneSoundBackend? backend,
  })  : _db = localDatabase,
        _backend = backend ?? createSoundBackend();

  static const String packKey = 'sound.pack';
  static const String ambientKey = 'sound.ambient';
  static const String ambientVolumeKey = 'sound.ambient_volume';
  static const String cueVolumeKey = 'sound.cue_volume';
  static const String autoStopOnPauseKey = 'sound.auto_stop_on_pause';
  static const String taskAlertsKey = 'sound.task_alerts';

  final LocalDatabase? _db;
  final KeystoneSoundBackend _backend;

  final Map<(KeystoneSoundPack, KeystoneCue), Uint8List> _cueCache =
      <(KeystoneSoundPack, KeystoneCue), Uint8List>{};
  final Map<KeystoneAmbient, Uint8List> _ambientCache =
      <KeystoneAmbient, Uint8List>{};

  KeystoneSoundPack _pack = KeystoneSoundPack.glyphPulse;
  KeystoneAmbient _ambient = KeystoneAmbient.off;
  double _ambientVolume = 0.25;
  double _cueVolume = 1.0;
  bool _autoStopOnPause = true;
  bool _taskAlertsEnabled = true;
  bool _initialized = false;

  KeystoneSoundPack get pack => _pack;
  KeystoneAmbient get ambient => _ambient;
  double get ambientVolume => _ambientVolume;
  double get cueVolume => _cueVolume;
  bool get autoStopOnPause => _autoStopOnPause;
  bool get taskAlertsEnabled => _taskAlertsEnabled;

  /// Loads persisted preferences from `app_settings`.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    final db = _db;
    if (db == null) return;
    try {
      final packRaw = await db.getSetting(packKey);
      final ambientRaw = await db.getSetting(ambientKey);
      final ambVolRaw = await db.getSetting(ambientVolumeKey);
      final cueVolRaw = await db.getSetting(cueVolumeKey);
      final autoStopRaw = await db.getSetting(autoStopOnPauseKey);
      final alertsRaw = await db.getSetting(taskAlertsKey);
      _pack = KeystoneSoundPack.fromName(packRaw);
      _ambient = KeystoneAmbient.fromName(ambientRaw);
      _ambientVolume = (double.tryParse(ambVolRaw ?? '') ?? 0.25).clamp(0.0, 1.0);
      _cueVolume = (double.tryParse(cueVolRaw ?? '') ?? 1.0).clamp(0.0, 1.0);
      _autoStopOnPause = autoStopRaw != 'false';
      _taskAlertsEnabled = alertsRaw != 'false';
    } catch (e) {
      debugPrint('KeystoneSoundService.init failed: $e');
    }
  }

  Future<void> setAmbientVolume(double volume) async {
    _ambientVolume = volume.clamp(0.0, 1.0);
    try {
      await _db?.setSetting(ambientVolumeKey, _ambientVolume.toStringAsFixed(2));
    } catch (e) {
      debugPrint('KeystoneSoundService.setAmbientVolume failed: $e');
    }
    if (_ambient != KeystoneAmbient.off) {
      final bytes = _ambientCache.putIfAbsent(
        _ambient,
        () => synthesizeAmbientLoop(_ambient),
      );
      if (bytes.isNotEmpty) {
        await _backend.startAmbientLoop(bytes, volume: _ambientVolume);
      }
    }
  }

  Future<void> setCueVolume(double volume) async {
    _cueVolume = volume.clamp(0.0, 1.0);
    try {
      await _db?.setSetting(cueVolumeKey, _cueVolume.toStringAsFixed(2));
    } catch (e) {
      debugPrint('KeystoneSoundService.setCueVolume failed: $e');
    }
  }

  Future<void> setAutoStopOnPause(bool enabled) async {
    _autoStopOnPause = enabled;
    try {
      await _db?.setSetting(autoStopOnPauseKey, enabled ? 'true' : 'false');
    } catch (e) {
      debugPrint('KeystoneSoundService.setAutoStopOnPause failed: $e');
    }
  }

  /// Updates the active sound pack and persists it.
  Future<void> setPack(KeystoneSoundPack next) async {
    _pack = next;
    try {
      await _db?.setSetting(packKey, next.name);
    } catch (e) {
      debugPrint('KeystoneSoundService.setPack failed: $e');
    }
  }

  /// Enables or disables reminder chimes for due tasks and persists the setting.
  Future<void> setTaskAlertsEnabled(bool enabled) async {
    _taskAlertsEnabled = enabled;
    try {
      await _db?.setSetting(taskAlertsKey, enabled ? 'true' : 'false');
    } catch (e) {
      debugPrint('KeystoneSoundService.setTaskAlertsEnabled failed: $e');
    }
  }

  /// Plays [cue] using the currently selected [KeystoneSoundPack].
  Future<void> playCue(KeystoneCue cue) async {
    if (_pack == KeystoneSoundPack.silent) return;
    final key = (_pack, cue);
    final bytes = _cueCache.putIfAbsent(
      key,
      () => synthesizeCue(_pack, cue),
    );
    if (bytes.isEmpty) return;
    await _backend.playWav(bytes, volume: _cueVolume);
  }

  /// Sets and persists the ambient soundscape, starting or stopping the loop.
  Future<void> setAmbient(KeystoneAmbient next) async {
    _ambient = next;
    try {
      await _db?.setSetting(ambientKey, next.name);
    } catch (e) {
      debugPrint('KeystoneSoundService.setAmbient failed: $e');
    }
    if (next == KeystoneAmbient.off) {
      _backend.stopAmbient();
      return;
    }
    final bytes = _ambientCache.putIfAbsent(
      next,
      () => synthesizeAmbientLoop(next),
    );
    if (bytes.isEmpty) {
      _backend.stopAmbient();
      return;
    }
    await _backend.startAmbientLoop(bytes, volume: _ambientVolume);
  }

  /// Stops any active ambient soundscape loop without changing the saved mode.
  void stopAmbient() {
    _backend.stopAmbient();
  }

  /// Releases audio resources.
  void dispose() {
    _backend.dispose();
  }
}
