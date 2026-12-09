/// Pure validators shared by forms and tests. They return an error key, or null when valid.
enum FieldError {
  required,
  invalidEmail,
  passwordTooShort,
  passwordWeak,
  passwordMismatch,
  tooLong,
}

abstract final class AuthValidators {
  static const minPasswordLength = 10;
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static FieldError? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return FieldError.required;
    return _email.hasMatch(v) ? null : FieldError.invalidEmail;
  }

  /// Mirrors the Supabase policy: 10+ characters with lowercase, uppercase and digits.
  static FieldError? newPassword(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return FieldError.required;
    if (v.length < minPasswordLength) return FieldError.passwordTooShort;
    final strong =
        v.contains(RegExp('[a-z]')) &&
        v.contains(RegExp('[A-Z]')) &&
        v.contains(RegExp('[0-9]'));
    return strong ? null : FieldError.passwordWeak;
  }

  static FieldError? confirmPassword(String? value, String original) {
    if ((value ?? '').isEmpty) return FieldError.required;
    return value == original ? null : FieldError.passwordMismatch;
  }

  static FieldError? requiredName(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return FieldError.required;
    return v.length > 80 ? FieldError.tooLong : null;
  }

  static FieldError? optionalName(String? value) =>
      (value?.trim().length ?? 0) > 80 ? FieldError.tooLong : null;

  static FieldError? notEmpty(String? value) =>
      (value ?? '').isEmpty ? FieldError.required : null;
}
