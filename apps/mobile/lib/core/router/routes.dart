/// Route paths in one place so features never hard-code strings.
abstract final class Routes {
  static const login = '/login';
  static const register = '/register';
  static const forgotPassword = '/forgot-password';
  static const resetPassword = '/reset-password';
  static const verifyEmail = '/verify-email';

  static const dashboard = '/dashboard';
  static const transactions = '/transactions';
  static const newTransaction = '/transactions/new';
  static String editTransaction(String id) => '/transactions/$id';
  static const copilot = '/copilot';
  static const more = '/more';
  static const household = '/more/household';
  static const accounts = '/more/accounts';
  static const import = '/more/import';
  static const categorization = '/more/categorization';
  static const budgets = '/more/budgets';
  static const rules = '/more/rules';
  static const subscriptions = '/more/subscriptions';
  static const debts = '/more/debts';
  static const goals = '/more/goals';
  static const forecast = '/more/forecast';
  static const reports = '/more/reports';
  static const admin = '/more/admin';
  static const alerts = '/dashboard/alerts';
  static const newAccount = '/more/accounts/new';
  static String editAccount(String id) => '/more/accounts/$id';

  /// Accepts a household invitation (`?token=`). Requires a session.
  static const invite = '/invite';

  /// Reachable without a session.
  static const Set<String> public = {
    login,
    register,
    forgotPassword,
    verifyEmail,
  };
}
