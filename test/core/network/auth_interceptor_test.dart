import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:syncpulse/core/constants/api_constants.dart';
import 'package:syncpulse/core/network/auth_interceptor.dart';
import 'package:syncpulse/core/network/token_storage.dart';

class MockTokenStorage extends Mock implements TokenStorage {}

typedef AdapterHandler = Future<ResponseBody> Function(RequestOptions options);

class _FakeHttpClientAdapter implements HttpClientAdapter {
  _FakeHttpClientAdapter(this._handler);

  final AdapterHandler _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonBody(Map<String, dynamic> data, int statusCode) {
  return ResponseBody.fromString(
    jsonEncode(data),
    statusCode,
    headers: const {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  late MockTokenStorage mockTokenStorage;
  late Dio dio;
  late Dio refreshDio;

  setUp(() {
    mockTokenStorage = MockTokenStorage();
    dio = Dio(BaseOptions(baseUrl: ApiConstants.baseUrl));
    refreshDio = Dio(BaseOptions(baseUrl: ApiConstants.baseUrl));
  });

  group('AuthInterceptor', () {
    test(
      'onRequest attaches Authorization Bearer header when token is present',
      () async {
        when(
          () => mockTokenStorage.getAccessToken(),
        ).thenAnswer((_) async => 'access-123');

        String? capturedAuthHeader;
        dio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
          capturedAuthHeader = options.headers['Authorization'] as String?;
          return _jsonBody({'tasks': []}, 200);
        });

        dio.interceptors.add(
          AuthInterceptor(
            tokenStorage: mockTokenStorage,
            refreshDio: refreshDio,
          ),
        );

        final response = await dio.get<Map<String, dynamic>>('/tasks');

        expect(response.statusCode, 200);
        expect(capturedAuthHeader, 'Bearer access-123');
      },
    );

    test(
      'single 401 refreshes token via refreshDio, saves tokens, and retries with new token',
      () async {
        when(
          () => mockTokenStorage.getAccessToken(),
        ).thenAnswer((_) async => 'expired-token');
        when(
          () => mockTokenStorage.getRefreshToken(),
        ).thenAnswer((_) async => 'refresh-token-1');
        when(
          () => mockTokenStorage.saveTokens(
            accessToken: 'fresh-token',
            refreshToken: 'refresh-token-2',
          ),
        ).thenAnswer((_) async {});

        dio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
          return _jsonBody({'message': 'Unauthorized'}, 401);
        });

        var refreshCalls = 0;
        String? retriedAuthHeader;
        refreshDio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
          if (options.path == ApiConstants.refreshTokenEndpoint ||
              options.path == ApiConstants.supabaseRefreshEndpoint) {
            refreshCalls++;
            return _jsonBody({
              'access_token': 'fresh-token',
              'refresh_token': 'refresh-token-2',
            }, 200);
          }
          retriedAuthHeader = options.headers['Authorization'] as String?;
          return _jsonBody({
            'tasks': ['ok'],
          }, 200);
        });

        dio.interceptors.add(
          AuthInterceptor(
            tokenStorage: mockTokenStorage,
            refreshDio: refreshDio,
          ),
        );

        final response = await dio.get<Map<String, dynamic>>('/tasks');

        expect(response.statusCode, 200);
        expect(response.data?['tasks'], ['ok']);
        expect(refreshCalls, 1);
        expect(retriedAuthHeader, 'Bearer fresh-token');
        verify(
          () => mockTokenStorage.saveTokens(
            accessToken: 'fresh-token',
            refreshToken: 'refresh-token-2',
          ),
        ).called(1);
      },
    );

    test(
      'concurrent 401s trigger only ONE /auth/refresh call and resolve both requests with new token',
      () async {
        var storedAccess = 'expired-token';
        var storedRefresh = 'refresh-token-1';

        when(
          () => mockTokenStorage.getAccessToken(),
        ).thenAnswer((_) async => storedAccess);
        when(
          () => mockTokenStorage.getRefreshToken(),
        ).thenAnswer((_) async => storedRefresh);
        when(
          () => mockTokenStorage.saveTokens(
            accessToken: any(named: 'accessToken'),
            refreshToken: any(named: 'refreshToken'),
          ),
        ).thenAnswer((invocation) async {
          storedAccess = invocation.namedArguments[#accessToken] as String;
          storedRefresh = invocation.namedArguments[#refreshToken] as String;
        });

        dio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
          if (options.headers['Authorization'] == 'Bearer fresh-token') {
            return _jsonBody({'ok': true}, 200);
          }
          return _jsonBody({'message': 'Unauthorized'}, 401);
        });

        var refreshCalls = 0;
        final retriedHeaders = <String?>[];
        refreshDio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
          if (options.path == ApiConstants.refreshTokenEndpoint ||
              options.path == ApiConstants.supabaseRefreshEndpoint) {
            refreshCalls++;
            await Future<void>.delayed(const Duration(milliseconds: 20));
            return _jsonBody({
              'access_token': 'fresh-token',
              'refresh_token': 'refresh-token-2',
            }, 200);
          }
          retriedHeaders.add(options.headers['Authorization'] as String?);
          return _jsonBody({'ok': true}, 200);
        });

        dio.interceptors.add(
          AuthInterceptor(
            tokenStorage: mockTokenStorage,
            refreshDio: refreshDio,
          ),
        );

        final responses = await Future.wait([
          dio.get<Map<String, dynamic>>('/tasks'),
          dio.get<Map<String, dynamic>>('/tasks'),
        ]);

        expect(responses, hasLength(2));
        expect(responses[0].statusCode, 200);
        expect(responses[1].statusCode, 200);
        expect(refreshCalls, 1);
        expect(retriedHeaders, ['Bearer fresh-token', 'Bearer fresh-token']);
      },
    );

    test(
      'refresh failure clears tokens and invokes onSessionExpired',
      () async {
        when(
          () => mockTokenStorage.getAccessToken(),
        ).thenAnswer((_) async => 'expired-token');
        when(
          () => mockTokenStorage.getRefreshToken(),
        ).thenAnswer((_) async => 'expired-refresh-token');
        when(() => mockTokenStorage.clearTokens()).thenAnswer((_) async {});

        var sessionExpiredCalled = false;

        dio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
          return _jsonBody({'message': 'Unauthorized'}, 401);
        });
        refreshDio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
          return _jsonBody({'message': 'Refresh token invalid'}, 401);
        });

        dio.interceptors.add(
          AuthInterceptor(
            tokenStorage: mockTokenStorage,
            refreshDio: refreshDio,
            onSessionExpired: () => sessionExpiredCalled = true,
          ),
        );

        await expectLater(
          dio.get<Map<String, dynamic>>('/tasks'),
          throwsA(isA<DioException>()),
        );

        expect(sessionExpiredCalled, isTrue);
        verify(() => mockTokenStorage.clearTokens()).called(1);
      },
    );
  });
}
