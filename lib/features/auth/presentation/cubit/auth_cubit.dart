import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/repositories/auth_repository.dart';
import 'auth_state.dart';

/// Coordinates authentication flows between the UI and [AuthRepository].
class AuthCubit extends Cubit<AuthState> {
  AuthCubit({required AuthRepository authRepository})
    : _repository = authRepository,
      super(const AuthInitial());

  static const String sessionExpiredMessage =
      'Session expired. Please sign in again.';

  final AuthRepository _repository;

  /// Resolves whether a persisted session exists (call on app start).
  Future<void> checkAuthStatus() async {
    final result = await _repository.getAuthenticatedUserEmail();
    if (isClosed) return;

    final email = result.email;
    if (result.failure != null || email == null) {
      // Preserve a transient message (e.g. expired verification link)
      // reported by the deep-link handler around app start-up.
      final current = state;
      emit(
        AuthUnauthenticated(
          message: current is AuthUnauthenticated ? current.message : null,
        ),
      );
    } else {
      emit(AuthAuthenticated(email: email));
    }
  }

  Future<void> login({required String email, required String password}) async {
    emit(const AuthLoading());
    final result = await _repository.login(
      email: email.trim(),
      password: password,
    );
    if (isClosed) return;

    final failure = result.failure;
    final signedInEmail = result.email;
    if (failure != null) {
      emit(AuthError(message: failure.message));
    } else if (signedInEmail != null) {
      emit(AuthAuthenticated(email: signedInEmail));
    } else {
      emit(const AuthError(message: 'Login failed. Please try again.'));
    }
  }

  Future<void> signUp({required String email, required String password}) async {
    emit(const AuthLoading());
    final result = await _repository.signUp(
      email: email.trim(),
      password: password,
    );
    if (isClosed) return;

    final failure = result.failure;
    if (failure != null) {
      emit(AuthError(message: failure.message));
      return;
    }

    if (result.needsEmailConfirmation) {
      emit(
        const AuthUnauthenticated(
          message: 'Check your email to confirm your account, then sign in.',
        ),
      );
      return;
    }

    final signedUpEmail = result.email;
    if (signedUpEmail != null) {
      emit(AuthAuthenticated(email: signedUpEmail));
    } else {
      emit(const AuthError(message: 'Sign up failed. Please try again.'));
    }
  }

  /// Clears the local session. The user is signed out even if clearing
  /// storage fails, so the UI never stays stuck in an authenticated state.
  Future<void> logout() async {
    if (state is AuthLoading) return;
    emit(const AuthLoading());
    final failure = await _repository.logout();
    if (isClosed) return;
    emit(AuthUnauthenticated(message: failure?.message));
  }

  /// Completes sign-in from an email-verification deep link
  /// (`keystone://auth/callback#access_token=…&refresh_token=…`).
  Future<void> handleEmailConfirmed({
    required String accessToken,
    required String refreshToken,
  }) async {
    final result = await _repository.completeEmailConfirmation(
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
    if (isClosed) return;
    final email = result.email;
    if (result.failure != null || email == null) {
      emit(
        AuthUnauthenticated(
          message:
              result.failure?.message ??
              'Could not verify your email. Please try signing in.',
        ),
      );
    } else {
      emit(AuthAuthenticated(email: email));
    }
  }

  /// Surfaces a failed verification redirect (e.g. expired link) on the
  /// login screen, unless the user is already signed in.
  void handleAuthRedirectError(String message) {
    if (isClosed || state is AuthAuthenticated) return;
    emit(AuthUnauthenticated(message: message));
  }

  /// Resends the signup confirmation email to [email] (deep-link target).
  Future<void> resendConfirmation(String email) async {
    final trimmed = email.trim();
    if (trimmed.isEmpty) {
      emit(
        const AuthUnauthenticated(
          message:
              'Enter your email above, then resend the verification email.',
        ),
      );
      return;
    }
    emit(const AuthLoading());
    final failure = await _repository.resendConfirmationEmail(trimmed);
    if (isClosed) return;
    if (failure != null) {
      emit(AuthError(message: failure.message));
    } else {
      emit(
        const AuthUnauthenticated(
          message:
              'Verification email sent. Open it on this phone and tap the link to finish signing in.',
        ),
      );
    }
  }

  /// Sends a password reset email to [email].
  Future<void> requestPasswordReset(String email) async {
    final trimmed = email.trim();
    if (trimmed.isEmpty) {
      emit(
        const AuthUnauthenticated(
          message: 'Please enter your email address to reset your password.',
        ),
      );
      return;
    }
    emit(const AuthLoading());
    final failure = await _repository.requestPasswordReset(trimmed);
    if (isClosed) return;
    if (failure != null) {
      emit(AuthError(message: failure.message));
    } else {
      emit(
        const AuthUnauthenticated(
          message:
              'If an account exists for that email, a reset link has been sent.',
        ),
      );
    }
  }

  /// Deletes the user's account remotely (when supported) and clears local data.
  Future<void> deleteAccount() async {
    if (state is AuthLoading) return;
    emit(const AuthLoading());
    final failure = await _repository.deleteAccount();
    if (isClosed) return;
    if (failure != null) {
      emit(AuthError(message: failure.message));
    } else {
      emit(
        const AuthUnauthenticated(
          message: 'Account deleted and local data cleared.',
        ),
      );
    }
  }

  /// Invoked by the network layer when token refresh fails.
  void handleSessionExpired() {
    if (isClosed) return;
    emit(const AuthUnauthenticated(message: sessionExpiredMessage));
  }
}
