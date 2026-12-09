import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/core/widgets/app_shell.dart';
import 'package:financepilot/core/widgets/placeholder_page.dart';
import 'package:financepilot/features/auth/presentation/pages/login_page.dart';
import 'package:financepilot/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_router.g.dart';

/// Auth guards (redirect to login, session validation) arrive in phase 2.
@Riverpod(keepAlive: true)
GoRouter appRouter(Ref ref) {
  final router = GoRouter(
    initialLocation: Routes.dashboard,
    routes: [
      GoRoute(path: Routes.login, builder: (_, _) => const LoginPage()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.dashboard,
                builder: (_, _) => const DashboardPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.transactions,
                builder: (context, _) =>
                    PlaceholderPage(title: (l) => l.navTransactions),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.copilot,
                builder: (context, _) =>
                    PlaceholderPage(title: (l) => l.navCopilot),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.more,
                builder: (context, _) =>
                    PlaceholderPage(title: (l) => l.navMore),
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
