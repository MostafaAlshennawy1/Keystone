import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:syncpulse/core/constants/api_constants.dart';
import 'package:syncpulse/core/errors/exceptions.dart';
import 'package:syncpulse/features/auth/data/datasources/auth_local_datasource.dart';

class MockFlutterSecureStorage extends Mock implements FlutterSecureStorage {}

void main() {
  late MockFlutterSecureStorage mockStorage;
  late AuthLocalDataSource dataSource;

  setUp(() {
    mockStorage = MockFlutterSecureStorage();
    dataSource = AuthLocalDataSource(secureStorage: mockStorage);

    when(
      () => mockStorage.delete(key: any(named: 'key')),
    ).thenAnswer((_) async {});
  });

  group('AuthLocalDataSource', () {
    group('PlatformException recovery', () {
      test(
        'getAccessToken returns null and clears all keys on PlatformException',
        () async {
          when(
            () => mockStorage.read(key: ApiConstants.accessTokenKey),
          ).thenThrow(PlatformException(code: 'DecryptionFailed'));

          final result = await dataSource.getAccessToken();

          expect(result, isNull);
          verify(
            () => mockStorage.delete(key: ApiConstants.accessTokenKey),
          ).called(1);
          verify(
            () => mockStorage.delete(key: ApiConstants.refreshTokenKey),
          ).called(1);
          verify(
            () => mockStorage.delete(key: ApiConstants.userEmailKey),
          ).called(1);
        },
      );

      test(
        'getRefreshToken returns null and clears all keys on PlatformException',
        () async {
          when(
            () => mockStorage.read(key: ApiConstants.refreshTokenKey),
          ).thenThrow(PlatformException(code: 'DecryptionFailed'));

          final result = await dataSource.getRefreshToken();

          expect(result, isNull);
          verify(
            () => mockStorage.delete(key: ApiConstants.accessTokenKey),
          ).called(1);
          verify(
            () => mockStorage.delete(key: ApiConstants.refreshTokenKey),
          ).called(1);
          verify(
            () => mockStorage.delete(key: ApiConstants.userEmailKey),
          ).called(1);
        },
      );

      test(
        'getUserEmail returns null and clears all keys on PlatformException',
        () async {
          when(
            () => mockStorage.read(key: ApiConstants.userEmailKey),
          ).thenThrow(PlatformException(code: 'DecryptionFailed'));

          final result = await dataSource.getUserEmail();

          expect(result, isNull);
          verify(
            () => mockStorage.delete(key: ApiConstants.accessTokenKey),
          ).called(1);
          verify(
            () => mockStorage.delete(key: ApiConstants.refreshTokenKey),
          ).called(1);
          verify(
            () => mockStorage.delete(key: ApiConstants.userEmailKey),
          ).called(1);
        },
      );
    });

    test(
      'caches token in memory after first read and after saveTokens',
      () async {
        when(
          () => mockStorage.read(key: ApiConstants.accessTokenKey),
        ).thenAnswer((_) async => 'tok');
        when(
          () => mockStorage.write(
            key: any(named: 'key'),
            value: any(named: 'value'),
          ),
        ).thenAnswer((_) async {});

        expect(await dataSource.getAccessToken(), 'tok');
        expect(await dataSource.getAccessToken(), 'tok');
        verify(
          () => mockStorage.read(key: ApiConstants.accessTokenKey),
        ).called(1);

        await dataSource.saveTokens(accessToken: 'tok2', refreshToken: 'ref2');
        // 'tok2' (not the stubbed read value 'tok') proves the save updated
        // the in-memory cache without another storage read.
        expect(await dataSource.getAccessToken(), 'tok2');
        expect(await dataSource.getRefreshToken(), 'ref2');
      },
    );

    group('non-PlatformException errors', () {
      test('getAccessToken throws CacheException on generic error', () async {
        when(
          () => mockStorage.read(key: ApiConstants.accessTokenKey),
        ).thenThrow(Exception('Unexpected storage failure'));

        await expectLater(
          dataSource.getAccessToken(),
          throwsA(isA<CacheException>()),
        );
        verifyNever(() => mockStorage.delete(key: any(named: 'key')));
      });

      test('getRefreshToken throws CacheException on generic error', () async {
        when(
          () => mockStorage.read(key: ApiConstants.refreshTokenKey),
        ).thenThrow(StateError('Corrupt state'));

        await expectLater(
          dataSource.getRefreshToken(),
          throwsA(isA<CacheException>()),
        );
        verifyNever(() => mockStorage.delete(key: any(named: 'key')));
      });

      test('getUserEmail throws CacheException on generic error', () async {
        when(
          () => mockStorage.read(key: ApiConstants.userEmailKey),
        ).thenThrow(Exception('Read error'));

        await expectLater(
          dataSource.getUserEmail(),
          throwsA(isA<CacheException>()),
        );
        verifyNever(() => mockStorage.delete(key: any(named: 'key')));
      });
    });
  });
}
