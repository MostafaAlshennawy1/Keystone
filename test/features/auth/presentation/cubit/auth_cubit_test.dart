import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:syncpulse/core/errors/failures.dart';
import 'package:syncpulse/features/auth/domain/repositories/auth_repository.dart';
import 'package:syncpulse/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:syncpulse/features/auth/presentation/cubit/auth_state.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late MockAuthRepository mockRepository;

  setUp(() {
    mockRepository = MockAuthRepository();
  });

  AuthCubit buildCubit() => AuthCubit(authRepository: mockRepository);

  group('email verification deep link', () {
    blocTest<AuthCubit, AuthState>(
      'handleEmailConfirmed emits AuthAuthenticated on success',
      setUp: () {
        when(
          () => mockRepository.completeEmailConfirmation(
            accessToken: 'acc',
            refreshToken: 'ref',
          ),
        ).thenAnswer((_) async => (failure: null, email: 'user@example.com'));
      },
      build: buildCubit,
      act: (cubit) =>
          cubit.handleEmailConfirmed(accessToken: 'acc', refreshToken: 'ref'),
      expect: () => [const AuthAuthenticated(email: 'user@example.com')],
    );

    blocTest<AuthCubit, AuthState>(
      'handleEmailConfirmed emits AuthUnauthenticated with failure message',
      setUp: () {
        when(
          () => mockRepository.completeEmailConfirmation(
            accessToken: 'bad',
            refreshToken: 'bad',
          ),
        ).thenAnswer(
          (_) async => (
            failure: const CacheFailure(message: 'storage broken'),
            email: null,
          ),
        );
      },
      build: buildCubit,
      act: (cubit) =>
          cubit.handleEmailConfirmed(accessToken: 'bad', refreshToken: 'bad'),
      expect: () => [const AuthUnauthenticated(message: 'storage broken')],
    );

    blocTest<AuthCubit, AuthState>(
      'handleAuthRedirectError surfaces the message when signed out',
      build: buildCubit,
      seed: () => const AuthUnauthenticated(),
      act: (cubit) => cubit.handleAuthRedirectError('link expired'),
      expect: () => [const AuthUnauthenticated(message: 'link expired')],
    );

    blocTest<AuthCubit, AuthState>(
      'resendConfirmation emits confirmation-sent message on success',
      setUp: () {
        when(
          () => mockRepository.resendConfirmationEmail('user@example.com'),
        ).thenAnswer((_) async => null);
      },
      build: buildCubit,
      act: (cubit) => cubit.resendConfirmation('user@example.com'),
      expect: () => [
        const AuthLoading(),
        isA<AuthUnauthenticated>().having(
          (s) => s.message,
          'message',
          contains('Verification email sent'),
        ),
      ],
    );

    blocTest<AuthCubit, AuthState>(
      'checkAuthStatus preserves a pending unauthenticated message',
      setUp: () {
        when(
          () => mockRepository.getAuthenticatedUserEmail(),
        ).thenAnswer((_) async => (failure: null, email: null));
      },
      build: buildCubit,
      seed: () => const AuthUnauthenticated(message: 'link expired'),
      act: (cubit) => cubit.checkAuthStatus(),
      // Emitting the identical state is deduped by Bloc; assert the
      // message survives in the resulting state instead.
      expect: () => <AuthState>[],
      verify: (cubit) {
        expect(cubit.state, const AuthUnauthenticated(message: 'link expired'));
      },
    );
  });
}
