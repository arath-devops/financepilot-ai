import 'dart:async';

import 'package:financepilot/features/auth/domain/auth_failure.dart';
import 'package:financepilot/features/auth/domain/auth_repository.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';

/// In-memory auth for widget tests. Set [nextFailure] to make the next action fail.
class FakeAuthRepository implements AuthRepository {
  new([AuthStatus initial = const Unauthenticated()])
    : _status = initial;

  final _controller = StreamController<AuthStatus>.broadcast();
  AuthStatus _status;
  AuthFailure? nextFailure;
  final calls = <String>[];

  static const user = AuthUser(
    id: 'u1',
    email: 'ana@test.mx',
    firstName: 'Ana',
  );

  void emit(AuthStatus status) {
    _status = status;
    _controller.add(status);
  }

  Future<void> _act(String name, [void Function()? effect]) async {
    calls.add(name);
    final failure = nextFailure;
    nextFailure = null;
    if (failure != null) throw failure;
    effect?.call();
  }

  @override
  AuthStatus get currentStatus => _status;

  @override
  Stream<AuthStatus> watchStatus() => _controller.stream;

  @override
  Future<void> signIn({
    required String email,
    required String password,
    required bool rememberMe,
  }) =>
      _act('signIn:$email:$rememberMe', () => emit(const Authenticated(user)));

  @override
  Future<bool> signUp(SignUpData data) async {
    await _act('signUp:${data.email}:${data.firstName}:${data.lastName}');
    return true;
  }

  @override
  Future<void> signInWithProvider(
    SocialProvider provider, {
    required bool rememberMe,
  }) => _act('oauth:${provider.name}');

  @override
  Future<void> sendPasswordReset(String email) => _act('reset:$email');

  @override
  Future<void> updatePassword(String newPassword) =>
      _act('updatePassword', () => emit(const Authenticated(user)));

  @override
  Future<void> resendVerification(String email) => _act('resend:$email');

  @override
  Future<void> signOut() =>
      _act('signOut', () => emit(const Unauthenticated()));
}
