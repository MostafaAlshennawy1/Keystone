import 'package:flutter/services.dart';

import '../database/local_database.dart';

/// Asks the native Android home-screen widget (`SyncPulseWidgetProvider`)
/// to re-read the local database and redraw.
///
/// Best-effort: on platforms without the widget (web/desktop/tests) the
/// platform-channel call is silently ignored.
class HomeWidgetService {
  HomeWidgetService({
    LocalDatabase? localDatabase,
    MethodChannel channel = const MethodChannel(channelName),
  }) : _localDatabase = localDatabase,
       _channel = channel;

  static const String channelName = 'syncpulse/home_widget';

  final LocalDatabase? _localDatabase;
  final MethodChannel _channel;

  /// Triggers a widget redraw. The active per-user database name is passed
  /// so the widget reads the signed-in user's database file.
  bool get hasActiveUser => _localDatabase?.hasActiveUser ?? false;

  Future<void> updateWidget() async {
    await _invokeUpdate(_localDatabase?.activeDatabaseName);
  }

  Future<void> clearWidget() => _invokeUpdate(null);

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
