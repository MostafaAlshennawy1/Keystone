import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../database/local_database.dart';
import 'web_theme_mirror.dart';

class ThemeCubit extends Cubit<ThemeMode> {
  ThemeCubit({required this.localDatabase})
    : super(_fromStringStatic(readMirroredThemeMode()));

  static const String _key = 'theme_mode';
  final LocalDatabase localDatabase;

  Future<void> loadTheme({bool resetIfUnset = false}) async {
    try {
      final raw = await localDatabase.getSetting(_key);
      if (isClosed) return;
      if (raw == null) {
        if (!resetIfUnset) return;
        writeMirroredThemeMode(ThemeMode.system.name);
        emit(ThemeMode.system);
        return;
      }
      final mode = _fromStringStatic(raw);
      writeMirroredThemeMode(mode.name);
      emit(mode);
    } catch (_) {
      // Preserve current mirrored state; never overwrite localStorage on error.
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    writeMirroredThemeMode(mode.name);
    emit(mode);
    try {
      await localDatabase.setSetting(_key, mode.name);
    } catch (_) {}
  }

  static ThemeMode _fromStringStatic(String? raw) {
    switch (raw) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }
}
