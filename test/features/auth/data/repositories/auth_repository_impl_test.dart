import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:syncpulse/core/constants/api_constants.dart';
import 'package:syncpulse/features/auth/data/datasources/auth_local_datasource.dart';
import 'package:syncpulse/features/auth/data/repositories/auth_repository_impl.dart';

class MockAuthLocalDataSource extends Mock implements AuthLocalDataSource {}

typedef _AdapterHandler = Future<ResponseBody> Function(RequestOptions options);

class _FakeHttpClientAdapter implements HttpClientAdapter {
  _FakeHttpClientAdapter(this._handler);

  final _AdapterHandler _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => _handler(options);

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

String _fakeJwt(Map<String, dynamic> payload) {
  final header = base64Url.encode(utf8.encode(jsonEncode({'alg': 'HS256'})));
  final body = base64Url.encode(utf8.encode(jsonEncode(payload)));
  return '$header.$body.sig';
}

void main() {
  late MockAuthLocalDataSource mockLocal;
  late Dio dio;
  late List<String?> userChanges;
  late AuthRepositoryImpl repository;

  setUp(() {
    mockLocal = MockAuthLocalDataSource();
    dio = Dio(BaseOptions(baseUrl: ApiConstants.baseUrl));
    userChanges = [];
    repository = AuthRepositoryImpl(
      dio: dio,
      localDataSource: mockLocal,
      onUserChanged: (email) async => userChanges.add(email),
      useSupabase: true,
    );

    when(
      () => mockLocal.saveTokens(
        accessToken: any(named: 'accessToken'),
        refreshToken: any(named: 'refreshToken'),
      ),
    ).thenAnswer((_) async {});
    when(() => mockLocal.saveUserEmail(any())).thenAnswer((_) async {});
    when(() => mockLocal.saveUserId(any())).thenAnswer((_) async {});
    when(() => mockLocal.getUserEmail()).thenAnswer((_) async => null);
  });

  group('AuthRepositoryImpl', () {
    test(
      'signUp passes redirect_to as query parameter and returns needsEmailConfirmation when no token is issued',
      () async {
        RequestOptions? captured;
        dio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
          captured = options;
          return _jsonBody({'id': 'user-42', 'email': 'new@example.com'}, 200);
        });

        final result = await repository.signUp(
          email: '  new@example.com  ',
          password: 'password123',
        );

        expect(result.failure, isNull);
        expect(result.email, 'new@example.com');
        expect(result.needsEmailConfirmation, isTrue);
        expect(captured?.path, ApiConstants.supabaseSignUpEndpoint);
        expect(
          captured?.queryParameters['redirect_to'],
          ApiConstants.authRedirectUrl,
        );
        final body = captured?.data as Map<String, dynamic>?;
        expect(body, {'email': 'new@example.com', 'password': 'password123'});
        expect(body?.containsKey('options'), isFalse);
        verify(() => mockLocal.saveUserEmail('new@example.com')).called(1);
        verify(() => mockLocal.saveUserId('user-42')).called(1);
      },
    );

    test(
      'resendConfirmationEmail passes redirect_to as query parameter and signup body',
      () async {
        RequestOptions? captured;
        dio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
          captured = options;
          return _jsonBody({}, 200);
        });

        final failure = await repository.resendConfirmationEmail(
          '  user@example.com ',
        );

        expect(failure, isNull);
        expect(captured?.path, ApiConstants.supabaseResendEndpoint);
        expect(
          captured?.queryParameters['redirect_to'],
          ApiConstants.authRedirectUrl,
        );
        expect(captured?.data, {
          'type': 'signup',
          'email': 'user@example.com',
        });
      },
    );

    test(
      'completeEmailConfirmation persists tokens and decoded JWT claims',
      () async {
        final jwt = _fakeJwt({
          'sub': 'uid-99',
          'email': 'verified@example.com',
        });

        final result = await repository.completeEmailConfirmation(
          accessToken: jwt,
          refreshToken: 'ref-99',
        );

        expect(result.failure, isNull);
        expect(result.email, 'verified@example.com');
        verify(
          () => mockLocal.saveTokens(accessToken: jwt, refreshToken: 'ref-99'),
        ).called(1);
        verify(
          () => mockLocal.saveUserEmail('verified@example.com'),
        ).called(1);
        verify(() => mockLocal.saveUserId('uid-99')).called(1);
        expect(userChanges, ['verified@example.com']);
      },
    );
  });
}
