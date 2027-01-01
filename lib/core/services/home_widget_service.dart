import 'dart:async';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/services.dart';

import '../database/local_database.dart';

/// Parsed destination payload received when the user taps an Android widget.
class WidgetLaunchTarget {
  const WidgetLaunchTarget({required this.route, this.focusMinutes});

  final String route;
  final int? focusMinutes;

  bool get opensNewTaskSheet => route.contains('action=new_task');

  static WidgetLaunchTarget? parse(Object? raw) {
    if (raw is String && raw.isNotEmpty) {
      return WidgetLaunchTarget(route: raw);
    }
    if (raw is Map) {
      final route = raw['route'];
      if (route is String && route.isNotEmpty) {
        final mins = raw['focusMinutes'];
        return WidgetLaunchTarget(
          route: route,
          focusMinutes: mins is int && mins > 0 ? mins : null,
        );
      }
    }
    return null;
  }
}

/// Asks the native Android home-screen widgets (`KeystoneWidgetUpdater`)
/// to re-read the local database and redraw.
///
/// Best-effort: on platforms without native widgets (web/desktop/tests) the
/// platform-channel call is silently ignored.
class HomeWidgetService {
  HomeWidgetService({
    LocalDatabase? localDatabase,
    MethodChannel channel = const MethodChannel(channelName),
  }) : _localDatabase = localDatabase,
       _channel = channel;

  static const String channelName = 'keystone/home_widget';
  static const Duration _debounceDelay = Duration(milliseconds: 400);

  /// Signals [TasksHomePage] to open the New Task bottom sheet when launched
  /// from a widget's `+` / `+ Task` button.
  static final ValueNotifier<bool> pendingNewTaskNotifier = ValueNotifier<bool>(
    false,
  );

  final LocalDatabase? _localDatabase;
  final MethodChannel _channel;
  Timer? _debounceTimer;

  /// Whether an account database is currently active.
  bool get hasActiveUser => _localDatabase?.hasActiveUser ?? false;

  /// Immediately triggers a redraw of all home-screen widgets.
  Future<void> updateWidget() async {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    await _invokeUpdate(_localDatabase?.activeDatabaseName);
  }

  /// Updates widget appearance theme (`auto`, `oled`, `bone`) and/or cosmetic
  /// `widget.accent` unlock flag across all 8 Android home-screen widgets.
  Future<void> updateWidgetTheme({
    String? theme,
    bool? accentUnlocked,
  }) async {
    try {
      await _channel.invokeMethod<void>('updateWidget', {
        'databaseName': _localDatabase?.activeDatabaseName,
        'widgetTheme': theme,
        'widgetAccentUnlocked': accentUnlocked,
      });
    } on MissingPluginException {
      // No native widget on this platform.
    } on PlatformException {
      // Ignore transient IPC error.
    }
  }

  /// Coalesces rapid consecutive mutations (e.g. bulk sync pulls) into one
  /// native broadcast after [_debounceDelay].
  void scheduleUpdate() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(_debounceDelay, () {
      _debounceTimer = null;
      unawaited(_invokeUpdate(_localDatabase?.activeDatabaseName));
    });
  }

  /// Clears stored database pointer and redraws all widgets to signed-out state.
  Future<void> clearWidget() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    return _invokeUpdate(null);
  }

  /// Registers a listener for warm widget taps and checks whether the app was
  /// launched directly from a home-screen widget.
  Future<void> initRouteListener(
    void Function(WidgetLaunchTarget target) onTarget,
  ) async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onWidgetRoute') {
        final target = WidgetLaunchTarget.parse(call.arguments);
        if (target != null) {
          onTarget(target);
        }
      }
    });
    try {
      final initial = await _channel.invokeMethod<Object?>(
        'getInitialWidgetRoute',
      );
      final target = WidgetLaunchTarget.parse(initial);
      if (target != null) {
        onTarget(target);
      }
    } on MissingPluginException {
      // No native widget on this platform (web/desktop/unit tests).
    } on PlatformException {
      // Ignore transient IPC failure.
    }
  }

  void dispose() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
  }

  Future<void> _invokeUpdate(String? databaseName) async {
    try {
      await _channel.invokeMethod<void>('updateWidget', {
        'databaseName': databaseName,
      });
    } on MissingPluginException {
      // No native widget on this platform (web/desktop/unit tests).
    } on PlatformException {
      // Widget not placed on the home screen or transient IPC failure;
      // the periodic AppWidget update will refresh it later.
    }
  }
}
