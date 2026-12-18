import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/core/database/local_database.dart';
import 'package:syncpulse/core/services/home_widget_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(HomeWidgetService.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
  });

  test(
    'updateWidget invokes native channel with active database name',
    () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });

      final service = HomeWidgetService(localDatabase: LocalDatabase());
      await service.updateWidget();

      expect(calls, hasLength(1));
      expect(calls.single.method, 'updateWidget');
      expect((calls.single.arguments as Map)['databaseName'], 'syncpulse.db');
    },
  );

  test(
    'updateWidget is a no-op when no native handler is registered',
    () async {
      final service = HomeWidgetService(localDatabase: LocalDatabase());
      // No mock handler: MissingPluginException must be swallowed.
      await expectLater(service.updateWidget(), completes);
    },
  );
}
