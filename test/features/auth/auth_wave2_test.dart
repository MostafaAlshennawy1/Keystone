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

  group('AuthCubit password reset (Wave 2)', () {
    blocTest<AuthCubit, AuthState>(
      'emits AuthLoading then AuthUnauthenticated confirmation on success',
      setUp: () {
        when(
          () => mockRepository.requestPasswordReset('user@example.com'),
        ).thenAnswer((_) async => null);
      },
      build: buildCubit,
      act: (cubit) => cubit.requestPasswordReset('  user@example.com  '),
      expect: () => [
        const AuthLoading(),
        const AuthUnauthenticated(
          message:
              'If an account exists for that email, a reset link has been sent.',
        ),
      ],
      verify: (_) {
        verify(
          () => mockRepository.requestPasswordReset('user@example.com'),
        ).called(1);
      },
    );

    blocTest<AuthCubit, AuthState>(
      'emits AuthLoading then AuthError when reset request fails',
      setUp: () {
        when(
          () => mockRepository.requestPasswordReset('user@example.com'),
        ).thenAnswer(
          (_) async => const ServerFailure(message: 'Rate limit exceeded'),
        );
      },
      build: buildCubit,
      act: (cubit) => cubit.requestPasswordReset('user@example.com'),
      expect: () => [
        const AuthLoading(),
        const AuthError(message: 'Rate limit exceeded'),
      ],
    );

    blocTest<AuthCubit, AuthState>(
      'emits AuthUnauthenticated without calling repository when email is empty',
      build: buildCubit,
      act: (cubit) => cubit.requestPasswordReset('   '),
      expect: () => [
        const AuthUnauthenticated(
          message: 'Please enter your email address to reset your password.',
        ),
      ],
      verify: (_) {
        verifyNever(() => mockRepository.requestPasswordReset(any()));
      },
    );
  });

  group('AuthCubit delete account (Wave 2)', () {
    blocTest<AuthCubit, AuthState>(
      'emits AuthLoading then AuthUnauthenticated deleted message on success',
      setUp: () {
        when(() => mockRepository.deleteAccount()).thenAnswer((_) async => null);
      },
      build: buildCubit,
      seed: () => const AuthAuthenticated(email: 'user@example.com'),
      act: (cubit) => cubit.deleteAccount(),
      expect: () => [
        const AuthLoading(),
        const AuthUnauthenticated(
          message: 'Account deleted and local data cleared.',
        ),
      ],
      verify: (_) {
        verify(() => mockRepository.deleteAccount()).called(1);
      },
    );

    blocTest<AuthCubit, AuthState>(
      'emits AuthLoading then AuthError on hard failure',
      setUp: () {
        when(() => mockRepository.deleteAccount()).thenAnswer(
          (_) async => const NetworkFailure(message: 'Connection lost'),
        );
      },
      build: buildCubit,
      seed: () => const AuthAuthenticated(email: 'user@example.com'),
      act: (cubit) => cubit.deleteAccount(),
      expect: () => [
        const AuthLoading(),
        const AuthError(message: 'Connection lost'),
      ],
    );
  });
}
