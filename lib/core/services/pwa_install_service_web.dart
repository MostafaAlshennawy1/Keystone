import 'dart:js_interop';
import 'package:web/web.dart' as web;

@JS('window.__keystoneCanInstall')
external JSBoolean? get _canInstallJs;

@JS('window.__keystoneIsStandalone')
external JSBoolean? get _isStandaloneJs;

@JS('window.__keystonePromptInstall')
external JSPromise<JSBoolean>? _promptInstallJs();

/// Web implementation for installing Keystone as a home-screen / desktop PWA
/// shortcut. Automatically hides once running in standalone/installed mode.
abstract final class PwaInstallService {
  static bool get _isStandalone {
    try {
      if (_isStandaloneJs?.toDart == true) return true;
      return web.window.matchMedia('(display-mode: standalone)').matches;
    } catch (_) {
      return false;
    }
  }

  static bool get canPromptInstall {
    try {
      return _canInstallJs?.toDart == true;
    } catch (_) {
      return false;
    }
  }

  static bool get isIosSafari {
    try {
      final ua = web.window.navigator.userAgent.toLowerCase();
      final isIos = ua.contains('iphone') || ua.contains('ipad') || ua.contains('ipod');
      final isWebkit = ua.contains('webkit') && !ua.contains('crios') && !ua.contains('fxios');
      return isIos && isWebkit;
    } catch (_) {
      return false;
    }
  }

  /// True only in a regular browser tab (not already installed as a PWA).
  static bool get shouldShowInstallButton => !_isStandalone;

  static Future<bool> promptInstall() async {
    try {
      final promise = _promptInstallJs();
      if (promise == null) return false;
      final accepted = await promise.toDart;
      return accepted.toDart;
    } catch (_) {
      return false;
    }
  }
}
