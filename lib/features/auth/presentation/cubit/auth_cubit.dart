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
      emit(const AuthUnauthenticated());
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

  /// Clears the local session. The user is signed out even if clearing
  /// storage fails, so the UI never stays stuck in an authenticated state.
  Future<void> logout() async {
    emit(const AuthLoading());
    final failure = await _repository.logout();
    if (isClosed) return;
    emit(AuthUnauthenticated(message: failure?.message));
  }

  /// Invoked by the network layer when token refresh fails.
  void handleSessionExpired() {
    if (isClosed) return;
    emit(const AuthUnauthenticated(message: sessionExpiredMessage));
  }
}
