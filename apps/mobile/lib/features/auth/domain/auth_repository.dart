import 'package:financepilot/features/auth/domain/auth_status.dart';

enum SocialProvider { google, apple, microsoft }

class SignUpData {
  const new({
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.password,
    this.secondLastName,
    this.locale = 'es-MX',
  });

  final String firstName;
  final String lastName;
  final String? secondLastName;
  final String email;
  final String password;
  final String locale;
}

/// Versions of the legal documents the user accepts at sign-up.
abstract final class LegalVersions {
  static const terms = '2026-12';
  static const privacy = '2026-12';
}

/// Contract for authentication. Implementations throw `AuthFailure`.
abstract interface class AuthRepository {
  AuthStatus get currentStatus;
  Stream<AuthStatus> watchStatus();

  Future<void> signIn({
    required String email,
    required String password,
    required bool rememberMe,
  });

  /// Returns true when the user must confirm the email before signing in.
  Future<bool> signUp(SignUpData data);

  Future<void> signInWithProvider(
    SocialProvider provider, {
    required bool rememberMe,
  });
  Future<void> sendPasswordReset(String email);
  Future<void> updatePassword(String newPassword);
  Future<void> resendVerification(String email);
  Future<void> signOut();
}
