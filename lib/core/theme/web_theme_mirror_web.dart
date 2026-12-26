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
    final resolved = (modeName == 'light' || modeName == 'dark')
        ? modeName
        : (web.window.matchMedia('(prefers-color-scheme: dark)').matches
            ? 'dark'
            : 'light');
    final bg = resolved == 'dark' ? '#0D0D0E' : '#F6F3EE';
    root.setAttribute('data-theme', resolved);
    final meta = web.document.getElementById('ks-theme-color');
    if (meta != null) meta.setAttribute('content', bg);
  } catch (_) {}
}
