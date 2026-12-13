import 'dart:async';

import 'package:financepilot/core/money/money_format.dart';
import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/core/widgets/app_shell.dart';
import 'package:financepilot/core/widgets/async_body.dart';
import 'package:financepilot/core/widgets/motion.dart';
import 'package:financepilot/features/accounts/presentation/controllers/accounts_providers.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/features/transactions/domain/transaction.dart';
import 'package:financepilot/features/transactions/presentation/controllers/transactions_providers.dart';
import 'package:financepilot/features/transactions/presentation/widgets/transaction_labels.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Movements of the current household: search, filters and infinite scroll.
class TransactionsPage extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends ConsumerState<TransactionsPage> {
  late final _search = TextEditingController(
    text: ref.read(transactionFilterStateProvider).query,
  );
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _setFilter(TransactionFilter Function(TransactionFilter f) change) {
    ref
        .read(transactionFilterStateProvider.notifier)
        .set(change(ref.read(transactionFilterStateProvider)));
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => _setFilter((f) => f.copyWith(query: text)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final list = ref.watch(transactionListProvider);
    final filter = ref.watch(transactionFilterStateProvider);
    final canWrite =
        ref.watch(currentHouseholdProvider).value?.myRole.canWrite ?? false;
    final hasAccounts =
        ref.watch(accountsOverviewProvider).value?.accounts.isNotEmpty ?? false;

    return Scaffold(
      appBar: AppBar(
        leading: shellMenuButton(context),
        title: Text(l.navTransactions),
        actions: [
          if (canWrite && hasAccounts)
            IconButton(
              tooltip: l.importTitle,
              icon: const Icon(Icons.upload_file),
              onPressed: () => context.go(Routes.import),
            ),
        ],
      ),
      floatingActionButton: canWrite && hasAccounts
          ? FloatingActionButton.extended(
              onPressed: () => context.push(Routes.newTransaction),
              icon: const Icon(Icons.add),
              label: Text(l.addTransaction),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              controller: _search,
              onChanged: _onSearch,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: l.searchTransactions,
                isDense: true,
              ),
            ),
          ),
          _FilterBar(filter: filter, onChange: _setFilter, search: _search),
          Expanded(
            child: AsyncBody(
              value: list,
              onRetry: () => ref.invalidate(transactionListProvider),
              data: (page) {
                if (page.items.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        filter.isEmpty
                            ? (hasAccounts
                                  ? l.transactionsEmpty
                                  : l.needAccountFirst)
                            : l.transactionsNoResults,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async =>
                      ref.invalidate(transactionListProvider),
                  child: _TransactionList(
                    page: page,
                    canWrite: canWrite,
                    onEnd: () =>
                        ref.read(transactionListProvider.notifier).loadMore(),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterBar extends ConsumerWidget {
  const new({
    required this.filter,
    required this.onChange,
    required this.search,
  });

  final TransactionFilter filter;
  final void Function(TransactionFilter Function(TransactionFilter f)) onChange;
  final TextEditingController search;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final accounts =
        ref.watch(accountsOverviewProvider).value?.accounts ?? const [];
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final locale = Localizations.localeOf(context).toLanguageTag();
    final account = accounts.where((a) => a.id == filter.accountId).firstOrNull;
    final category = categories
        .where((c) => c.id == filter.categoryId)
        .firstOrNull;
    final dates = filter.from == null
        ? l.filterDates
        : '${DateFormat.MMMd(locale).format(filter.from!)} – '
              '${DateFormat.MMMd(locale).format(filter.to!)}';

    Future<String?> pick(String title, List<(String?, String)> options) =>
        showModalBottomSheet<String?>(
          context: context,
          isScrollControlled: true,
          builder: (context) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                ListTile(title: Text(title)),
                for (final (id, label) in options)
                  ListTile(
                    title: Text(label),
                    // An empty string means "all".
                    onTap: () => Navigator.pop(context, id ?? ''),
                  ),
              ],
            ),
          ),
        );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        spacing: 8,
        children: [
          FilterChip(
            label: Text(account?.name ?? l.filterAccount),
            selected: account != null,
            onSelected: (_) async {
              final id = await pick(l.filterAccount, [
                (null, l.filterAll),
                for (final a in accounts) (a.id, a.name),
              ]);
              if (id == null) return;
              onChange(
                (f) => f.copyWith(accountId: () => id.isEmpty ? null : id),
              );
            },
          ),
          FilterChip(
            key: const Key('filter-category'),
            label: Text(
              filter.uncategorized
                  ? l.filterUncategorized
                  : category?.name ?? l.filterCategory,
            ),
            selected: category != null || filter.uncategorized,
            onSelected: (_) async {
              const none = '#none';
              final id = await pick(l.filterCategory, [
                (null, l.filterAll),
                (none, l.filterUncategorized),
                for (final c in categories) (c.id, c.name),
              ]);
              if (id == null) return;
              onChange(
                (f) => f.copyWith(
                  categoryId: () => id.isEmpty || id == none ? null : id,
                  uncategorized: id == none,
                ),
              );
            },
          ),
          FilterChip(
            label: Text(dates),
            selected: filter.from != null,
            onSelected: (_) async {
              final now = DateTime.now();
              final range = await showDateRangePicker(
                context: context,
                firstDate: DateTime(now.year - 10),
                lastDate: DateTime(now.year + 1),
                initialDateRange: filter.from == null
                    ? null
                    : DateTimeRange(start: filter.from!, end: filter.to!),
              );
              if (range == null) return;
              onChange(
                (f) => f.copyWith(range: () => (range.start, range.end)),
              );
            },
          ),
          for (final d in TxDirection.values)
            ChoiceChip(
              label: Text(d.label(l)),
              selected: filter.direction == d,
              onSelected: (on) =>
                  onChange((f) => f.copyWith(direction: () => on ? d : null)),
            ),
          if (!filter.isEmpty)
            ActionChip(
              avatar: const Icon(Icons.close, size: 18),
              label: Text(l.clearFilters),
              onPressed: () {
                search.clear();
                onChange((_) => const TransactionFilter());
              },
            ),
        ],
      ),
    );
  }
}

class _TransactionList extends StatelessWidget {
  const new({required this.page, required this.canWrite, required this.onEnd});

  final TransactionPage page;
  final bool canWrite;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final today = DateUtils.dateOnly(DateTime.now());
    String header(DateTime d) {
      final day = DateUtils.dateOnly(d);
      if (day == today) return l.today;
      if (day == today.subtract(const Duration(days: 1))) return l.yesterday;
      return DateFormat.yMMMEd(locale).format(day);
    }

    final items = page.items;
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: items.length + (page.hasMore ? 1 : 0),
      itemBuilder: (context, i) {
        if (i >= items.length) {
          WidgetsBinding.instance.addPostFrameCallback((_) => onEnd());
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final tx = items[i];
        final newDay =
            i == 0 ||
            DateUtils.dateOnly(items[i - 1].postedAt) !=
                DateUtils.dateOnly(tx.postedAt);
        final theme = Theme.of(context);
        final tile = ListTile(
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              tx.isTransfer ? Icons.swap_horiz : categoryIcon(tx.categoryIcon),
              color: theme.colorScheme.primary,
              size: 20,
            ),
          ),
          title: Text(
            tx.description,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            '${tx.categoryName ?? l.noCategory} · ${tx.accountName}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Text(
            formatMoney(tx.signedAmount, tx.currency, locale: locale),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: tx.signedAmount > 0 && !tx.isTransfer
                  ? Colors.green.shade700
                  : null,
            ),
          ),
          onTap: canWrite
              ? () => context.push(Routes.editTransaction(tx.id))
              : null,
        );
        if (!newDay) return staggered(i, tile);
        return staggered(
          i,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text(
                  header(tx.postedAt),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              tile,
            ],
          ),
        );
      },
    );
  }
}
