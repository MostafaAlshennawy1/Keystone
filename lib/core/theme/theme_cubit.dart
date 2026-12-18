import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../database/local_database.dart';

class ThemeCubit extends Cubit<ThemeMode> {
  ThemeCubit({required this.localDatabase}) : super(ThemeMode.system);

  static const String _key = 'theme_mode';
  final LocalDatabase localDatabase;

  Future<void> loadTheme() async {
    try {
      final raw = await localDatabase.getSetting(_key);
      if (isClosed) return;
      emit(_fromString(raw));
    } catch (_) {
      if (!isClosed) emit(ThemeMode.system);
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    emit(mode);
    try {
      await localDatabase.setSetting(_key, mode.name);
    } catch (_) {}
  }

  ThemeMode _fromString(String? raw) {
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
