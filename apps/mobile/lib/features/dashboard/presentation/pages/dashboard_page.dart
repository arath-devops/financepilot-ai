import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/features/accounts/presentation/controllers/accounts_providers.dart';
import 'package:financepilot/features/accounts/presentation/pages/accounts_page.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// For now: net worth, or the "add your first account" call to action.
/// Real KPIs and charts arrive in phase 8.
class DashboardPage extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final overview = ref.watch(accountsOverviewProvider).value;
    final canWrite =
        ref.watch(currentHouseholdProvider).value?.myRole.canWrite ?? false;
    final Widget body;
    if (overview == null) {
      body = Center(child: Text(l.dashboardEmpty, textAlign: TextAlign.center));
    } else if (overview.accounts.isEmpty) {
      body = EmptyAccounts(
        onAdd: canWrite ? () => context.go(Routes.newAccount) : null,
      );
    } else {
      body = ListView(
        children: [
          InkWell(
            onTap: () => context.go(Routes.accounts),
            child: NetWorthCard(overview: overview),
          ),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(l.navDashboard)),
      body: body,
    );
  }
}
