import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:syncpulse/core/services/auth_deep_link_service.dart';
import 'package:syncpulse/features/auth/presentation/cubit/auth_cubit.dart';

class MockAuthCubit extends Mock implements AuthCubit {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('parseAuthRedirect', () {
    test('parses success tokens from the URL fragment on keystone://auth/callback', () {
      final redirect = parseAuthRedirect(
        'keystone://auth/callback#access_token=acc123&refresh_token=ref456&type=signup',
      );

      expect(redirect.isSuccess, isTrue);
      expect(redirect.accessToken, 'acc123');
      expect(redirect.refreshToken, 'ref456');
      expect(redirect.type, 'signup');
      expect(redirect.errorMessage, isNull);
    });

    test('ignores legacy syncpulse:// scheme and query-string tokens', () {
      final legacy = parseAuthRedirect(
        'syncpulse://auth/callback#access_token=acc123&refresh_token=ref456',
      );
      expect(legacy.ignored, isTrue);
      expect(legacy.isSuccess, isFalse);

      final queryTokens = parseAuthRedirect(
        'keystone://auth/callback?access_token=evil&refresh_token=evil',
      );
      expect(queryTokens.ignored, isTrue);
      expect(queryTokens.isSuccess, isFalse);
    });

    test('marks recovery links distinctly', () {
      final recovery = parseAuthRedirect(
        'keystone://auth/callback#access_token=acc&refresh_token=ref&type=recovery',
      );
      expect(recovery.isSuccess, isTrue);
      expect(recovery.isRecovery, isTrue);
    });

    test('maps otp_expired to a friendly resend message', () {
      final redirect = parseAuthRedirect(
        'keystone://auth/callback#error=access_denied&error_code=otp_expired&error_description=Email+link+is+invalid+or+has+expired',
      );

      expect(redirect.isSuccess, isFalse);
      expect(redirect.errorMessage, contains('expired'));
      expect(redirect.errorMessage, contains('Request a new one'));
    });

    test('falls back to error_description for other errors', () {
      final redirect = parseAuthRedirect(
        'keystone://auth/callback#error=access_denied&error_description=Something+went+wrong',
      );

      expect(redirect.errorMessage, contains('Something went wrong'));
    });
  });

  group('AuthDeepLinkService', () {
    const channel = MethodChannel(AuthDeepLinkService.channelName);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    late MockAuthCubit mockAuthCubit;
    late AuthDeepLinkService service;
    String? initialLink;

    setUp(() {
      mockAuthCubit = MockAuthCubit();
      service = AuthDeepLinkService(authCubit: mockAuthCubit, channel: channel);

      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getInitialLink') return initialLink;
        return null;
      });
      when(
        () => mockAuthCubit.handleEmailConfirmed(
          accessToken: any(named: 'accessToken'),
          refreshToken: any(named: 'refreshToken'),
        ),
      ).thenAnswer((_) async {});
    });

    tearDown(() async {
      await service.dispose();
      messenger.setMockMethodCallHandler(channel, null);
    });

    test('cold-start success link completes sign-in via AuthCubit', () async {
      initialLink =
          'keystone://auth/callback#access_token=acc&refresh_token=ref';

      await service.handleInitialLink();

      verify(
        () => mockAuthCubit.handleEmailConfirmed(
          accessToken: 'acc',
          refreshToken: 'ref',
        ),
      ).called(1);
      expect(service.pendingErrorMessage, isNull);
    });

    test(
      'cold-start expired link is stashed for display after first frame',
      () async {
        initialLink =
            'keystone://auth/callback#error=access_denied&error_code=otp_expired&error_description=Email+link+is+invalid+or+has+expired';

        await service.handleInitialLink();

        expect(service.pendingErrorMessage, contains('expired'));
        verifyNever(
          () => mockAuthCubit.handleEmailConfirmed(
            accessToken: any(named: 'accessToken'),
            refreshToken: any(named: 'refreshToken'),
          ),
        );
      },
    );

    test('warm-start link is forwarded immediately', () async {
      when(
        () => mockAuthCubit.handleAuthRedirectError(any()),
      ).thenAnswer((_) async {});
      service.init();

      await messenger.handlePlatformMessage(
        AuthDeepLinkService.channelName,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall(
            'onAuthLink',
            'keystone://auth/callback#error=access_denied&error_code=otp_expired',
          ),
        ),
        (_) {},
      );
      await pumpEventQueue();

      verify(
        () => mockAuthCubit.handleAuthRedirectError(
          any(that: contains('expired')),
        ),
      ).called(1);
    });
  });
}
