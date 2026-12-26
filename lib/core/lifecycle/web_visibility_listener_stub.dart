/// Handle returned by [attachWebVisibilityListener] to detach listeners.
abstract interface class WebVisibilityHandle {
  void dispose();
}

/// No-op listener handle for non-web platforms.
class _NoopWebVisibilityHandle implements WebVisibilityHandle {
  const _NoopWebVisibilityHandle();

  @override
  void dispose() {}
}

/// Attaches browser visibility/focus listeners on web; no-op elsewhere.
WebVisibilityHandle attachWebVisibilityListener(void Function() onVisible) {
  return const _NoopWebVisibilityHandle();
}
