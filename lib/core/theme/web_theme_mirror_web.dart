import 'package:web/web.dart' as web;

const String _storageKey = 'keystone.theme_mode';

/// Reads the mirrored theme mode (`'light'`, `'dark'`, or `'system'`)
/// synchronously from `localStorage` before Flutter's first frame paints.
String? readMirroredThemeMode() {
  try {
    return web.window.localStorage.getItem(_storageKey);
  } catch (_) {
    return null;
  }
}

/// Mirrors the chosen theme mode to `localStorage` and updates
/// `<html data-theme="...">` so subsequent reloads paint the exact right splash.
void writeMirroredThemeMode(String modeName) {
  try {
    web.window.localStorage.setItem(_storageKey, modeName);
    final root = web.document.documentElement;
    if (root == null) return;
    if (modeName == 'light' || modeName == 'dark') {
      root.setAttribute('data-theme', modeName);
    } else {
      final prefersDark = web.window.matchMedia('(prefers-color-scheme: dark)').matches;
      root.setAttribute('data-theme', prefersDark ? 'dark' : 'light');
    }
  } catch (_) {}
}
