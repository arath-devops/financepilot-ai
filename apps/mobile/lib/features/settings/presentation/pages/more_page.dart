import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/core/widgets/app_shell.dart';
import 'package:financepilot/features/admin/presentation/controllers/admin_providers.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:financepilot/features/auth/presentation/controllers/auth_providers.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Settings hub: household, accounts and sign out (profile and preferences come later).
class MorePage extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final status = ref.watch(authStatusProvider).value;
    final user = status is Authenticated ? status.user : null;
    return Scaffold(
      appBar: AppBar(leading: shellMenuButton(context), title: Text(l.navMore)),
      body: ListView(
        children: [
          if (user != null)
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person_outline)),
              title: Text(user.firstName ?? user.email),
              subtitle: Text(user.email),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.home_outlined),
            title: Text(l.householdTitle),
            subtitle: Text(l.householdSubtitle),
            onTap: () => context.go(Routes.household),
          ),
          ListTile(
            leading: const Icon(Icons.account_balance_outlined),
            title: Text(l.accountsTitle),
            subtitle: Text(l.accountsSubtitle),
            onTap: () => context.go(Routes.accounts),
          ),
          ListTile(
            leading: const Icon(Icons.upload_file),
            title: Text(l.importTitle),
            subtitle: Text(l.importSubtitle),
            onTap: () => context.go(Routes.import),
          ),
          ListTile(
            leading: const Icon(Icons.savings_outlined),
            title: Text(l.budgetsTitle),
            subtitle: Text(l.budgetsSubtitle),
            onTap: () => context.go(Routes.budgets),
          ),
          ListTile(
            leading: const Icon(Icons.rule),
            title: Text(l.rulesTitle),
            subtitle: Text(l.rulesSubtitle),
            onTap: () => context.go(Routes.rules),
          ),
          ListTile(
            leading: const Icon(Icons.autorenew),
            title: Text(l.subscriptionsTitle),
            subtitle: Text(l.subscriptionsSubtitle),
            onTap: () => context.go(Routes.subscriptions),
          ),
          ListTile(
            leading: const Icon(Icons.credit_card_off_outlined),
            title: Text(l.debtsTitle),
            subtitle: Text(l.debtsSubtitle),
            onTap: () => context.go(Routes.debts),
          ),
          ListTile(
            leading: const Icon(Icons.flag_outlined),
            title: Text(l.goalsTitle),
            subtitle: Text(l.goalsSubtitle),
            onTap: () => context.go(Routes.goals),
          ),
          ListTile(
            leading: const Icon(Icons.insights_outlined),
            title: Text(l.forecastTitle),
            subtitle: Text(l.forecastSubtitle),
            onTap: () => context.go(Routes.forecast),
          ),
          ListTile(
            leading: const Icon(Icons.summarize_outlined),
            title: Text(l.reportsTitle),
            subtitle: Text(l.reportsSubtitle),
            onTap: () => context.go(Routes.reports),
          ),
          ListTile(
            leading: const Icon(Icons.auto_awesome_outlined),
            title: Text(l.categorizationTitle),
            subtitle: Text(l.categorizationSubtitle),
            onTap: () => context.go(Routes.categorization),
          ),
          if (ref.watch(isAdminProvider).value ?? false)
            ListTile(
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: Text(l.adminTitle),
              subtitle: Text(l.adminSubtitle),
              onTap: () => context.go(Routes.admin),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout),
            title: Text(l.signOut),
            onTap: () => ref
                .read(authActionProvider.notifier)
                .run((repo) => repo.signOut()),
          ),
        ],
      ),
    );
  }
}
