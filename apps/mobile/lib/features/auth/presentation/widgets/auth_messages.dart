import 'package:financepilot/features/auth/domain/auth_failure.dart';
import 'package:financepilot/features/auth/domain/validators.dart';
import 'package:financepilot/l10n/app_localizations.dart';

extension AuthMessages on AppLocalizations {
  String? fieldError(FieldError? error) => switch (error) {
    null => null,
    FieldError.required => errorRequired,
    FieldError.invalidEmail => errorInvalidEmail,
    FieldError.passwordTooShort => errorPasswordTooShort,
    FieldError.passwordWeak => errorPasswordWeak,
    FieldError.passwordMismatch => errorPasswordMismatch,
    FieldError.tooLong => errorTooLong,
  };

  String authError(Object? error) =>
      switch (error is AuthFailure ? error.kind : AuthFailureKind.unknown) {
        AuthFailureKind.invalidCredentials => authErrorInvalidCredentials,
        AuthFailureKind.emailNotConfirmed => authErrorEmailNotConfirmed,
        AuthFailureKind.emailInUse => authErrorEmailInUse,
        AuthFailureKind.weakPassword => authErrorWeakPassword,
        AuthFailureKind.samePassword => authErrorSamePassword,
        AuthFailureKind.rateLimited => authErrorRateLimited,
        AuthFailureKind.network => authErrorNetwork,
        AuthFailureKind.sessionExpired => authErrorSessionExpired,
        AuthFailureKind.backendUnavailable => authErrorBackendUnavailable,
        AuthFailureKind.unknown => authErrorUnknown,
      };
}
