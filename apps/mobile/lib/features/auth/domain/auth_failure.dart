/// Errors the UI knows how to explain. Anything else is [AuthFailureKind.unknown].
enum AuthFailureKind {
  invalidCredentials,
  emailNotConfirmed,
  emailInUse,
  weakPassword,
  samePassword,
  rateLimited,
  network,
  sessionExpired,
  backendUnavailable,
  unknown,
}

class AuthFailure implements Exception {
  const new(this.kind, [this.debugMessage]);

  final AuthFailureKind kind;
  final String? debugMessage;

  @override
  String toString() =>
      'AuthFailure(${kind.name}${debugMessage == null ? '' : ': $debugMessage'})';
}
