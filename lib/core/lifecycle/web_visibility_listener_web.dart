import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Handle returned by [attachWebVisibilityListener] to detach listeners.
abstract interface class WebVisibilityHandle {
  void dispose();
}

class _BrowserWebVisibilityHandle implements WebVisibilityHandle {
  _BrowserWebVisibilityHandle(this._onVisible) {
    _visibilityListener = ((web.Event _) {
      if (web.document.visibilityState == 'visible') {
        _scheduleNotify();
      }
    }).toJS;
    _focusListener = ((web.Event _) {
      _scheduleNotify();
    }).toJS;

    web.document.addEventListener('visibilitychange', _visibilityListener);
    web.window.addEventListener('focus', _focusListener);
  }

  static const Duration _debounceDuration = Duration(milliseconds: 300);

  final void Function() _onVisible;
  late final JSFunction _visibilityListener;
  late final JSFunction _focusListener;
  Timer? _debounceTimer;
  bool _disposed = false;

  void _scheduleNotify() {
    if (_disposed) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(_debounceDuration, () {
      _debounceTimer = null;
      if (_disposed) return;
      _onVisible();
    });
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    web.document.removeEventListener('visibilitychange', _visibilityListener);
    web.window.removeEventListener('focus', _focusListener);
  }
}

/// Attaches browser `visibilitychange` (when visible) and window `focus`
/// listeners, debounced by 300ms.
WebVisibilityHandle attachWebVisibilityListener(void Function() onVisible) {
  return _BrowserWebVisibilityHandle(onVisible);
}
