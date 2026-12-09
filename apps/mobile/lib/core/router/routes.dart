/// Route paths in one place so features never hard-code strings.
abstract final class Routes {
  static const login = '/login';
  static const register = '/register';
  static const forgotPassword = '/forgot-password';
  static const resetPassword = '/reset-password';
  static const verifyEmail = '/verify-email';

  static const dashboard = '/dashboard';
  static const transactions = '/transactions';
  static const copilot = '/copilot';
  static const more = '/more';

  /// Reachable without a session.
  static const Set<String> public = {
    login,
    register,
    forgotPassword,
    verifyEmail,
  };
}
