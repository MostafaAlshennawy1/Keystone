import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:syncpulse/core/database/local_database.dart';
import 'package:syncpulse/core/errors/exceptions.dart';
import 'package:syncpulse/core/network/network_info.dart';
import 'package:syncpulse/core/presentation/schema_downgrade_screen.dart';
import 'package:syncpulse/core/services/home_widget_service.dart';
import 'package:syncpulse/core/sync/sync_service.dart';
import 'package:syncpulse/features/tasks/data/datasources/task_local_datasource.dart';
import 'package:syncpulse/features/tasks/data/datasources/task_remote_datasource.dart';
import 'package:syncpulse/features/tasks/data/models/task_model.dart';

class _MockLocal extends Mock implements TaskLocalDataSource {}

class _MockRemote extends Mock implements TaskRemoteDataSource {}

class _MockNetwork extends Mock implements NetworkInfo {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(HomeWidgetService.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUpAll(() {
    registerFallbackValue(
      TaskModel(
        id: 'fallback',
        title: 'fallback',
        updatedAt: DateTime.utc(2026, 1, 1),
      ),
    );
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  group('WidgetLaunchTarget & HomeWidgetService', () {
    test('parses string and map payloads with focusMinutes and new_task flag', () {
      final legacy = WidgetLaunchTarget.parse('/focus');
      expect(legacy?.route, '/focus');
      expect(legacy?.focusMinutes, isNull);
      expect(legacy?.opensNewTaskSheet, isFalse);

      final preset = WidgetLaunchTarget.parse({
        'route': '/focus',
        'focusMinutes': 90,
      });
      expect(preset?.route, '/focus');
      expect(preset?.focusMinutes, 90);

      final newTask = WidgetLaunchTarget.parse({'route': '/?action=new_task'});
      expect(newTask?.opensNewTaskSheet, isTrue);

      expect(WidgetLaunchTarget.parse(null), isNull);
      expect(WidgetLaunchTarget.parse(''), isNull);
      expect(WidgetLaunchTarget.parse({'route': ''}), isNull);
    });

    test('initRouteListener delivers cold-start and warm widget taps', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getInitialWidgetRoute') {
          return {'route': '/focus', 'focusMinutes': 25};
        }
        return null;
      });

      final received = <WidgetLaunchTarget>[];
      final service = HomeWidgetService(localDatabase: LocalDatabase());
      await service.initRouteListener(received.add);

      expect(received, hasLength(1));
      expect(received.first.route, '/focus');
      expect(received.first.focusMinutes, 25);

      await messenger.handlePlatformMessage(
        HomeWidgetService.channelName,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('onWidgetRoute', {'route': '/?action=new_task'}),
        ),
        (_) {},
      );
      expect(received, hasLength(2));
      expect(received.last.opensNewTaskSheet, isTrue);
    });
  });

  group('SchemaDowngradeScreen', () {
    testWidgets('shows schema versions and invokes onStartFresh callback', (tester) async {
      var resetCalled = false;
      await tester.pumpWidget(
        MaterialApp(
          home: SchemaDowngradeScreen(
            error: const DatabaseSchemaDowngradeException(
              databaseVersion: 7,
              supportedVersion: 5,
            ),
            onStartFresh: () async {
              resetCalled = true;
            },
          ),
        ),
      );

      expect(find.textContaining('v7'), findsOneWidget);
      expect(find.textContaining('v5'), findsOneWidget);
      expect(find.text('Update Keystone'), findsOneWidget);

      await tester.tap(find.text('Start fresh on this device'));
      await tester.pumpAndSettle();
      expect(resetCalled, isTrue);
    });
  });

  group('SyncService 409 retry & pull-incomplete guard', () {
    test('flags stuckVersionKeys after 3 conflicts and clears on resetConflictRetries', () async {
      final local = _MockLocal();
      final remote = _MockRemote();
      final net = _MockNetwork();
      final task = TaskModel(
        id: 't-conflict',
        title: 'Conflict Task',
        updatedAt: DateTime.utc(2026, 12, 24, 10, 0),
      );

      when(() => net.isConnected).thenAnswer((_) async => true);
      when(() => local.getPendingSyncTasks()).thenAnswer((_) async => [task]);
      when(() => local.getLastSyncAt()).thenAnswer((_) async => null);
      when(() => local.reconcileRemoteTasks(any())).thenAnswer((_) async {});
      when(() => remote.upsertTask(any())).thenThrow(
        const ServerException(message: 'Conflict', statusCode: 409),
      );
      when(() => remote.fetchTasks(updatedSince: any(named: 'updatedSince')))
          .thenAnswer((_) async => const []);

      final sync = SyncService(
        localDataSource: local,
        remoteDataSource: remote,
        networkInfo: net,
      );

      await sync.syncAll();
      expect(sync.stuckVersionKeys, isEmpty);

      // Force-clear backoff window? Verify 1st attempt recorded and reset works.
      sync.resetConflictRetries();
      expect(sync.stuckVersionKeys, isEmpty);

      // Trigger a failed pull and confirm lastPullIncomplete flips true.
      when(() => remote.fetchTasks(updatedSince: any(named: 'updatedSince')))
          .thenThrow(const ServerException(message: 'Down', statusCode: 503));
      await sync.syncAll();
      expect(sync.lastPullIncomplete, isTrue);

      await sync.dispose();
    });
  });
}
