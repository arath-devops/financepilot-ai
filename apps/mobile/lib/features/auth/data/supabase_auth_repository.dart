import 'dart:async';

import 'package:financepilot/features/auth/data/remember_me_store.dart';
import 'package:financepilot/features/auth/domain/auth_failure.dart';
import 'package:financepilot/features/auth/domain/auth_repository.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

class SupabaseAuthRepository implements AuthRepository {
  new({
    required this._auth,
    required this._rememberMe,
    required this._redirectUrl,
  });

  final GoTrueClient _auth;
  final RememberMeStore _rememberMe;
  final String _redirectUrl;
  bool _recovering = false;

  @override
  AuthStatus get currentStatus => _map(_auth.currentSession);

  @override
  Stream<AuthStatus> watchStatus() => _auth.onAuthStateChange.map((state) {
    if (state.event == AuthChangeEvent.passwordRecovery) _recovering = true;
    if (state.event == AuthChangeEvent.signedOut) _recovering = false;
    return _map(state.session);
  });

  AuthStatus _map(Session? session) {
    final user = session?.user;
    if (user == null) return const Unauthenticated();
    final authUser = AuthUser(
      id: user.id,
      email: user.email ?? '',
      firstName:
          user.userMetadata?['first_name'] as String? ??
          user.userMetadata?['given_name'] as String?,
    );
    return _recovering ? RecoveringPassword(authUser) : Authenticated(authUser);
  }

  @override
  Future<void> signIn({
    required String email,
    required String password,
    required bool rememberMe,
  }) => _guard(() async {
    await _auth.signInWithPassword(email: email.trim(), password: password);
    await _rememberMe.write(value: rememberMe);
  });

  @override
  Future<bool> signUp(SignUpData data) => _guard(() async {
    final res = await _auth.signUp(
      email: data.email.trim(),
      password: data.password,
      emailRedirectTo: _redirectUrl,
      data: {
        'first_name': data.firstName.trim(),
        'last_name': data.lastName.trim(),
        if (data.secondLastName?.trim().isNotEmpty ?? false)
          'second_last_name': data.secondLastName!.trim(),
        'locale': data.locale,
        'terms_version': LegalVersions.terms,
        'privacy_version': LegalVersions.privacy,
      },
    );
    // Supabase hides existing accounts: a user without identities means the email is taken.
    if (res.user != null && (res.user!.identities?.isEmpty ?? false)) {
      throw const AuthFailure(AuthFailureKind.emailInUse);
    }
    return res.session == null;
  });

  @override
  Future<void> signInWithProvider(
    SocialProvider provider, {
    required bool rememberMe,
  }) => _guard(() async {
    await _rememberMe.write(value: rememberMe);
    await _auth.signInWithOAuth(
      switch (provider) {
        SocialProvider.google => OAuthProvider.google,
        SocialProvider.apple => OAuthProvider.apple,
        SocialProvider.microsoft => OAuthProvider.azure,
      },
      redirectTo: _redirectUrl,
      scopes: provider == SocialProvider.microsoft
          ? 'email openid profile'
          : null,
    );
  });

  @override
  Future<void> sendPasswordReset(String email) => _guard(
    () => _auth.resetPasswordForEmail(email.trim(), redirectTo: _redirectUrl),
  );

  @override
  Future<void> updatePassword(String newPassword) => _guard(() async {
    await _auth.updateUser(UserAttributes(password: newPassword));
    _recovering = false;
  });

  @override
  Future<void> resendVerification(String email) => _guard(
    () => _auth.resend(
      type: OtpType.signup,
      email: email.trim(),
      emailRedirectTo: _redirectUrl,
    ),
  );

  @override
  Future<void> signOut() => _guard(() async {
    _recovering = false;
    await _auth.signOut();
  });

  /// Applies "Recordarme = false" at startup by ending the persisted session.
  Future<void> enforceRememberMe() async {
    if (_auth.currentSession != null && !await _rememberMe.read()) {
      await _auth.signOut();
    }
  }

  Future<T> _guard<T>(Future<T> Function() op) async {
    try {
      return await op();
    } on AuthFailure {
      rethrow;
    } on AuthException catch (e) {
      throw AuthFailure(mapAuthErrorCode(e.code, e.statusCode), e.message);
    } on TimeoutException catch (e) {
      throw AuthFailure(AuthFailureKind.network, e.message);
    } on Exception catch (e) {
      // SocketException / ClientException (no dart:io import so web builds stay clean).
      final text = e.toString();
      final offline =
          text.contains('SocketException') ||
          text.contains('ClientException') ||
          text.contains('Failed host lookup');
      throw AuthFailure(
        offline ? AuthFailureKind.network : AuthFailureKind.unknown,
        text,
      );
    }
  }
}

/// Maps Supabase Auth error codes (https://supabase.com/docs/guides/auth/debugging/error-codes).
AuthFailureKind mapAuthErrorCode(String? code, String? statusCode) =>
    switch (code) {
      'invalid_credentials' => AuthFailureKind.invalidCredentials,
      'email_not_confirmed' => AuthFailureKind.emailNotConfirmed,
      'user_already_exists' || 'email_exists' => AuthFailureKind.emailInUse,
      'weak_password' => AuthFailureKind.weakPassword,
      'same_password' => AuthFailureKind.samePassword,
      'over_request_rate_limit' ||
      'over_email_send_rate_limit' => AuthFailureKind.rateLimited,
      'session_expired' ||
      'session_not_found' ||
      'refresh_token_not_found' => AuthFailureKind.sessionExpired,
      _ when statusCode == '429' => AuthFailureKind.rateLimited,
      _ => AuthFailureKind.unknown,
    };
