/// Session state the router and UI react to.
sealed class AuthStatus {
  const new();
}

final class Unauthenticated extends AuthStatus {
  const new();
}

final class Authenticated extends AuthStatus {
  const new(this.user);
  final AuthUser user;
}

/// The user opened a password-recovery link and must choose a new password.
final class RecoveringPassword extends AuthStatus {
  const new(this.user);
  final AuthUser user;
}

class AuthUser {
  const new({required this.id, required this.email, this.firstName});

  final String id;
  final String email;
  final String? firstName;
}
