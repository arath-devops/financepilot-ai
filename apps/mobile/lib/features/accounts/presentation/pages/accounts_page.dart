import 'package:financepilot/core/money/money_format.dart';
import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/core/widgets/async_body.dart';
import 'package:financepilot/features/accounts/domain/account.dart';
import 'package:financepilot/features/accounts/presentation/controllers/accounts_providers.dart';
import 'package:financepilot/features/accounts/presentation/widgets/account_labels.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Accounts of the current household with the net worth in its base currency.
class AccountsPage extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final overview = ref.watch(accountsOverviewProvider);
    final canWrite =
        ref.watch(currentHouseholdProvider).value?.myRole.canWrite ?? false;
    return Scaffold(
      appBar: AppBar(title: Text(l.accountsTitle)),
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              onPressed: () => context.push(Routes.newAccount),
              icon: const Icon(Icons.add),
              label: Text(l.addAccount),
            )
          : null,
      body: AsyncBody(
        value: overview,
        onRetry: () => ref.invalidate(accountsOverviewProvider),
        data: (overview) {
          if (overview == null) return Center(child: Text(l.householdNone));
          if (overview.accounts.isEmpty) {
            return EmptyAccounts(
              onAdd: canWrite ? () => context.push(Routes.newAccount) : null,
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(accountsOverviewProvider),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                NetWorthCard(overview: overview),
                for (final a in overview.accounts)
                  _AccountTile(
                    account: a,
                    onTap: canWrite
                        ? () => context.push(Routes.editAccount(a.id))
                        : null,
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

String _locale(BuildContext context) =>
    Localizations.localeOf(context).toLanguageTag();

class NetWorthCard extends StatelessWidget {
  const new({required this.overview, super.key});

  final AccountsOverview overview;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final locale = _locale(context);
    String money(double v) =>
        formatMoney(v, overview.baseCurrency, locale: locale);
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.netWorth, style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            Text(
              money(overview.netWorth),
              key: const Key('net-worth'),
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              children: [
                Text('${l.assets}: ${money(overview.assets)}'),
                Text('${l.liabilities}: ${money(overview.liabilities)}'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountTile extends ConsumerWidget {
  const new({required this.account, required this.onTap});

  final Account account;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final locale = _locale(context);
    final institutions = ref.watch(institutionsProvider).value ?? const [];
    final institution = institutions
        .where((i) => i.id == account.institutionId)
        .firstOrNull;
    final details = [
      account.type.label(l),
      ?institution?.name,
      if (account.last4 != null) '•••• ${account.last4}',
      if (account.visibility == AccountVisibility.private) l.visibilityPrivate,
    ].join(' · ');
    final converted = account.currency != account.baseCurrency;
    return ListTile(
      leading: CircleAvatar(child: Icon(account.type.icon)),
      title: Text(account.name),
      subtitle: Text(details),
      onTap: onTap,
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            formatMoney(
              account.type.isLiability
                  ? -account.balance.abs()
                  : account.balance,
              account.currency,
              locale: locale,
            ),
          ),
          if (converted)
            Text(
              l.inBaseCurrency(
                formatMoney(
                  account.netWorthBase,
                  account.baseCurrency,
                  locale: locale,
                ),
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

/// Empty state shared with the dashboard.
class EmptyAccounts extends StatelessWidget {
  const new({required this.onAdd, super.key});

  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.account_balance_outlined, size: 48),
            const SizedBox(height: 12),
            Text(l.accountsEmpty, textAlign: TextAlign.center),
            if (onAdd != null) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add),
                label: Text(l.addFirstAccount),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
