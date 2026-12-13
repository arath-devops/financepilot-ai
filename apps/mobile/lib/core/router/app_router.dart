import 'package:financepilot/core/router/auth_redirect.dart';
import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/core/widgets/app_shell.dart';
import 'package:financepilot/features/accounts/presentation/pages/account_form_page.dart';
import 'package:financepilot/features/accounts/presentation/pages/accounts_page.dart';
import 'package:financepilot/features/admin/presentation/pages/admin_page.dart';
import 'package:financepilot/features/alerts/presentation/pages/alerts_page.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:financepilot/features/auth/presentation/controllers/auth_providers.dart';
import 'package:financepilot/features/auth/presentation/pages/forgot_password_page.dart';
import 'package:financepilot/features/auth/presentation/pages/login_page.dart';
import 'package:financepilot/features/auth/presentation/pages/register_page.dart';
import 'package:financepilot/features/auth/presentation/pages/reset_password_page.dart';
import 'package:financepilot/features/auth/presentation/pages/verify_email_page.dart';
import 'package:financepilot/features/budgets/presentation/pages/budgets_page.dart';
import 'package:financepilot/features/categorization/presentation/pages/categorization_page.dart';
import 'package:financepilot/features/copilot/presentation/pages/copilot_page.dart';
import 'package:financepilot/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:financepilot/features/debts/presentation/pages/debts_page.dart';
import 'package:financepilot/features/forecast/presentation/pages/forecast_page.dart';
import 'package:financepilot/features/goals/presentation/pages/goals_page.dart';
import 'package:financepilot/features/household/presentation/pages/accept_invite_page.dart';
import 'package:financepilot/features/household/presentation/pages/household_page.dart';
import 'package:financepilot/features/imports/presentation/pages/import_page.dart';
import 'package:financepilot/features/reports/presentation/pages/reports_page.dart';
import 'package:financepilot/features/rules/presentation/pages/rules_page.dart';
import 'package:financepilot/features/settings/presentation/pages/more_page.dart';
import 'package:financepilot/features/subscriptions/presentation/pages/subscriptions_page.dart';
import 'package:financepilot/features/transactions/presentation/pages/transaction_form_page.dart';
import 'package:financepilot/features/transactions/presentation/pages/transactions_page.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_router.g.dart';

@Riverpod(keepAlive: true)
GoRouter appRouter(Ref ref) {
  // Re-run redirects whenever the session changes (sign-in, sign-out, expiry, recovery link).
  final refresh = ValueNotifier<int>(0);
  ref
    ..listen(authStatusProvider, (_, _) => refresh.value++)
    ..onDispose(refresh.dispose);

  AuthStatus status() =>
      ref.read(authStatusProvider).value ??
      ref.read(authRepositoryProvider).currentStatus;

  final router = GoRouter(
    initialLocation: Routes.dashboard,
    refreshListenable: refresh,
    redirect: (_, state) => authRedirect(status: status(), location: state.uri),
    routes: [
      GoRoute(
        path: Routes.login,
        builder: (_, state) =>
            LoginPage(from: state.uri.queryParameters['from']),
      ),
      GoRoute(path: Routes.register, builder: (_, _) => const RegisterPage()),
      GoRoute(
        path: Routes.forgotPassword,
        builder: (_, _) => const ForgotPasswordPage(),
      ),
      GoRoute(
        path: Routes.resetPassword,
        builder: (_, _) => const ResetPasswordPage(),
      ),
      GoRoute(
        path: Routes.verifyEmail,
        builder: (_, state) =>
            VerifyEmailPage(email: state.uri.queryParameters['email'] ?? ''),
      ),
      GoRoute(
        path: Routes.invite,
        builder: (_, state) =>
            AcceptInvitePage(token: state.uri.queryParameters['token']),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, state, shell) =>
            AppShell(shell: shell, location: state.uri.path),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.dashboard,
                builder: (_, _) => const DashboardPage(),
                routes: [
                  GoRoute(
                    path: 'alerts',
                    builder: (_, _) => const AlertsPage(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.transactions,
                builder: (_, _) => const TransactionsPage(),
                routes: [
                  GoRoute(
                    path: 'new',
                    builder: (_, _) => const TransactionFormPage(),
                  ),
                  GoRoute(
                    path: ':id',
                    builder: (_, state) => TransactionFormPage(
                      transactionId: state.pathParameters['id'],
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.copilot,
                builder: (_, _) => const CopilotPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.more,
                builder: (_, _) => const MorePage(),
                routes: [
                  GoRoute(
                    path: 'household',
                    builder: (_, _) => const HouseholdPage(),
                  ),
                  GoRoute(
                    path: 'import',
                    builder: (_, _) => const ImportPage(),
                  ),
                  GoRoute(
                    path: 'categorization',
                    builder: (_, _) => const CategorizationPage(),
                  ),
                  GoRoute(
                    path: 'budgets',
                    builder: (_, _) => const BudgetsPage(),
                  ),
                  GoRoute(path: 'rules', builder: (_, _) => const RulesPage()),
                  GoRoute(
                    path: 'subscriptions',
                    builder: (_, _) => const SubscriptionsPage(),
                  ),
                  GoRoute(path: 'debts', builder: (_, _) => const DebtsPage()),
                  GoRoute(path: 'goals', builder: (_, _) => const GoalsPage()),
                  GoRoute(
                    path: 'forecast',
                    builder: (_, _) => const ForecastPage(),
                  ),
                  GoRoute(
                    path: 'reports',
                    builder: (_, _) => const ReportsPage(),
                  ),
                  GoRoute(path: 'admin', builder: (_, _) => const AdminPage()),
                  GoRoute(
                    path: 'accounts',
                    builder: (_, _) => const AccountsPage(),
                    routes: [
                      GoRoute(
                        path: 'new',
                        builder: (_, _) => const AccountFormPage(),
                      ),
                      GoRoute(
                        path: ':id',
                        builder: (_, state) => AccountFormPage(
                          accountId: state.pathParameters['id'],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
}
