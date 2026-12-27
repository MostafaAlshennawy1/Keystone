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
  static const String taskAlertsKey = 'sound.task_alerts';

  final LocalDatabase? _db;
  final KeystoneSoundBackend _backend;

  final Map<(KeystoneSoundPack, KeystoneCue), Uint8List> _cueCache =
      <(KeystoneSoundPack, KeystoneCue), Uint8List>{};
  final Map<KeystoneAmbient, Uint8List> _ambientCache =
      <KeystoneAmbient, Uint8List>{};

  KeystoneSoundPack _pack = KeystoneSoundPack.glyphPulse;
  KeystoneAmbient _ambient = KeystoneAmbient.off;
  bool _taskAlertsEnabled = true;
  bool _initialized = false;

  KeystoneSoundPack get pack => _pack;
  KeystoneAmbient get ambient => _ambient;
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
      final alertsRaw = await db.getSetting(taskAlertsKey);
      _pack = KeystoneSoundPack.fromName(packRaw);
      _ambient = KeystoneAmbient.fromName(ambientRaw);
      _taskAlertsEnabled = alertsRaw != 'false';
    } catch (_) {}
  }

  /// Updates the active sound pack and persists it.
  Future<void> setPack(KeystoneSoundPack next) async {
    _pack = next;
    try {
      await _db?.setSetting(packKey, next.name);
    } catch (_) {}
  }

  /// Enables or disables reminder chimes for due tasks and persists the setting.
  Future<void> setTaskAlertsEnabled(bool enabled) async {
    _taskAlertsEnabled = enabled;
    try {
      await _db?.setSetting(taskAlertsKey, enabled ? 'true' : 'false');
    } catch (_) {}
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
    await _backend.playWav(bytes);
  }

  /// Sets and persists the ambient soundscape, starting or stopping the loop.
  Future<void> setAmbient(KeystoneAmbient next) async {
    _ambient = next;
    try {
      await _db?.setSetting(ambientKey, next.name);
    } catch (_) {}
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
    await _backend.startAmbientLoop(bytes);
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
