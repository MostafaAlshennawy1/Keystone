import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:syncpulse/core/constants/api_constants.dart';
import 'package:syncpulse/core/network/dio_client.dart';
import 'package:syncpulse/core/network/mock_remote_interceptor.dart';
import 'package:syncpulse/core/network/token_storage.dart';

class MockTokenStorage extends Mock implements TokenStorage {}

void main() {
  late Directory tempDir;
  late String storagePath;
  late MockTokenStorage mockTokenStorage;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('syncpulse_mock_');
    storagePath = p.join(tempDir.path, 'mock_tasks.json');
    mockTokenStorage = MockTokenStorage();

    when(
      () => mockTokenStorage.getAccessToken(),
    ).thenAnswer((_) async => 'valid_access_token');
    when(
      () => mockTokenStorage.getRefreshToken(),
    ).thenAnswer((_) async => 'valid_refresh_token');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('MockRemoteInterceptor persistence', () {
    test(
      'persists PUT /tasks/custom-1 to disk and reloads it plus seeded tasks in a new interceptor instance',
      () async {
        final dioClient = DioClient(
          tokenStorage: mockTokenStorage,
          useMockRemote: true,
          mockStoragePath: storagePath,
        );

        final customTaskPayload = <String, dynamic>{
          'id': 'custom-1',
          'title': 'Persisted custom task',
          'description': 'Survives simulated app restart',
          'priority': 2,
          'due_date': DateTime.utc(2026, 6, 1).toIso8601String(),
          'is_completed': false,
          'updated_at': DateTime.utc(2026, 5, 1, 12).toIso8601String(),
        };

        final putResponse = await dioClient.dio.put<Map<String, dynamic>>(
          '${ApiConstants.tasksEndpoint}/custom-1',
          data: customTaskPayload,
        );

        expect(putResponse.statusCode, 200);
        expect(File(storagePath).existsSync(), isTrue);

        // Simulate an app restart by creating a brand new MockRemoteInterceptor
        // pointing at the same persisted JSON file.
        final restartedInterceptor = MockRemoteInterceptor(
          storageFilePath: storagePath,
          simulatedLatency: Duration.zero,
        );
        final restartedDio = Dio(BaseOptions(baseUrl: ApiConstants.baseUrl))
          ..interceptors.add(restartedInterceptor);

        final getResponse = await restartedDio.get<Map<String, dynamic>>(
          ApiConstants.tasksEndpoint,
          options: Options(
            headers: {'Authorization': 'Bearer valid_access_token'},
          ),
        );

        expect(getResponse.statusCode, 200);
        final tasks = (getResponse.data?['tasks'] as List<dynamic>)
            .cast<Map<String, dynamic>>();
        final taskIds = tasks.map((t) => t['id'] as String).toSet();

        expect(
          taskIds,
          containsAll(['custom-1', 'seed-task-001', 'seed-task-002']),
        );

        final persistedCustom = tasks.firstWhere((t) => t['id'] == 'custom-1');
        expect(persistedCustom['title'], 'Persisted custom task');
        expect(
          persistedCustom['description'],
          'Survives simulated app restart',
        );
      },
    );
  });
}
