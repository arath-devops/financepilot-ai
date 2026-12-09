import 'package:financepilot/core/router/auth_redirect.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const user = AuthUser(id: 'u', email: 'a@b.mx');
  String? go(AuthStatus s, String loc) =>
      authRedirect(status: s, location: Uri.parse(loc));

  group('unauthenticated', () {
    test('stays on public routes', () {
      for (final p in [
        '/login',
        '/register',
        '/forgot-password',
        '/verify-email?email=a@b.mx',
      ]) {
        expect(go(const Unauthenticated(), p), isNull, reason: p);
      }
    });
    test('protected route goes to login and remembers where it was', () {
      expect(
        go(const Unauthenticated(), '/transactions'),
        '/login?from=%2Ftransactions',
      );
    });
    test('reset password without recovery session goes to plain login', () {
      expect(go(const Unauthenticated(), '/reset-password'), '/login');
    });
  });

  group('authenticated', () {
    test('leaves auth screens for the dashboard', () {
      expect(go(const Authenticated(user), '/login'), '/dashboard');
      expect(go(const Authenticated(user), '/register'), '/dashboard');
    });
    test('returns to the original location after login', () {
      expect(
        go(const Authenticated(user), '/login?from=%2Ftransactions'),
        '/transactions',
      );
    });
    test('ignores external redirect targets', () {
      expect(
        go(const Authenticated(user), '/login?from=%2F%2Fevil.com'),
        '/dashboard',
      );
      expect(
        go(const Authenticated(user), '/login?from=https://evil.com'),
        '/dashboard',
      );
    });
    test('stays on protected routes', () {
      expect(go(const Authenticated(user), '/copilot'), isNull);
    });
  });

  test('recovery session is pinned to reset password', () {
    expect(go(const RecoveringPassword(user), '/dashboard'), '/reset-password');
    expect(go(const RecoveringPassword(user), '/reset-password'), isNull);
  });
}
