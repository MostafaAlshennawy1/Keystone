import 'package:equatable/equatable.dart';

/// All possible authentication states. `sealed` enables exhaustive `switch`.
sealed class AuthState extends Equatable {
  const AuthState();

  @override
  List<Object?> get props => const [];
}

/// Session status has not been resolved yet (app start-up).
final class AuthInitial extends AuthState {
  const AuthInitial();
}

/// A login/logout/status check is in progress.
final class AuthLoading extends AuthState {
  const AuthLoading();
}

/// A valid session exists for [email].
final class AuthAuthenticated extends AuthState {
  const AuthAuthenticated({required this.email});

  final String email;

  @override
  List<Object?> get props => [email];
}

/// Recovery link accepted; user must set a new password before continuing (Item 6).
final class AuthPasswordResetRequired extends AuthState {
  const AuthPasswordResetRequired({required this.email});

  final String email;

  @override
  List<Object?> get props => [email];
}

/// No session. Optional [message] explains why (e.g. session expired).
final class AuthUnauthenticated extends AuthState {
  const AuthUnauthenticated({this.message});

  final String? message;

  @override
  List<Object?> get props => [message];
}

/// An auth operation failed with a user-facing [message].
final class AuthError extends AuthState {
  const AuthError({required this.message});

  final String message;

  @override
  List<Object?> get props => [message];
}
