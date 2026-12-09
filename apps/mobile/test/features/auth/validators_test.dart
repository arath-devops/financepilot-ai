import 'package:financepilot/features/auth/data/supabase_auth_repository.dart';
import 'package:financepilot/features/auth/domain/auth_failure.dart';
import 'package:financepilot/features/auth/domain/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('email', () {
    expect(AuthValidators.email(''), FieldError.required);
    expect(AuthValidators.email('ana@'), FieldError.invalidEmail);
    expect(AuthValidators.email(' ana@test.mx '), isNull);
  });

  test('new password follows the Supabase policy', () {
    expect(AuthValidators.newPassword(''), FieldError.required);
    expect(AuthValidators.newPassword('Abc12345'), FieldError.passwordTooShort);
    expect(AuthValidators.newPassword('abcdefghij1'), FieldError.passwordWeak);
    expect(AuthValidators.newPassword('ABCDEFGHIJ1'), FieldError.passwordWeak);
    expect(AuthValidators.newPassword('Abcdefghijk'), FieldError.passwordWeak);
    expect(AuthValidators.newPassword('Finanzas2026'), isNull);
  });

  test('confirm password and names', () {
    expect(
      AuthValidators.confirmPassword('x', 'y'),
      FieldError.passwordMismatch,
    );
    expect(AuthValidators.confirmPassword('x', 'x'), isNull);
    expect(AuthValidators.requiredName('  '), FieldError.required);
    expect(AuthValidators.optionalName('a' * 81), FieldError.tooLong);
    expect(AuthValidators.optionalName(''), isNull);
  });

  test('maps Supabase auth error codes', () {
    expect(
      mapAuthErrorCode('invalid_credentials', '400'),
      AuthFailureKind.invalidCredentials,
    );
    expect(
      mapAuthErrorCode('email_not_confirmed', '400'),
      AuthFailureKind.emailNotConfirmed,
    );
    expect(
      mapAuthErrorCode('user_already_exists', '422'),
      AuthFailureKind.emailInUse,
    );
    expect(
      mapAuthErrorCode('weak_password', '422'),
      AuthFailureKind.weakPassword,
    );
    expect(mapAuthErrorCode(null, '429'), AuthFailureKind.rateLimited);
    expect(mapAuthErrorCode('something_new', '500'), AuthFailureKind.unknown);
  });
}
