import 'package:financepilot/features/auth/domain/auth_failure.dart';
import 'package:financepilot/features/auth/domain/auth_repository.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';

/// Used when the app runs without backend config: screens render, actions explain why they fail.
class UnavailableAuthRepository implements AuthRepository {
  const new();

  static const _failure = AuthFailure(AuthFailureKind.backendUnavailable);

  @override
  AuthStatus get currentStatus => const Unauthenticated();

  @override
  Stream<AuthStatus> watchStatus() => const Stream.empty();

  @override
  Future<void> signIn({
    required String email,
    required String password,
    required bool rememberMe,
  }) => Future.error(_failure);

  @override
  Future<bool> signUp(SignUpData data) => Future.error(_failure);

  @override
  Future<void> signInWithProvider(
    SocialProvider provider, {
    required bool rememberMe,
  }) => Future.error(_failure);

  @override
  Future<void> sendPasswordReset(String email) => Future.error(_failure);

  @override
  Future<void> updatePassword(String newPassword) => Future.error(_failure);

  @override
  Future<void> resendVerification(String email) => Future.error(_failure);

  @override
  Future<void> signOut() async {}
}
