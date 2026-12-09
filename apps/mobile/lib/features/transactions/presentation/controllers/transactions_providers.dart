import 'package:financepilot/core/config/config_provider.dart';
import 'package:financepilot/core/supabase/supabase_provider.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/features/transactions/data/supabase_transaction_repository.dart';
import 'package:financepilot/features/transactions/domain/transaction.dart';
import 'package:financepilot/features/transactions/domain/transaction_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'transactions_providers.g.dart';

@Riverpod(keepAlive: true)
TransactionRepository transactionRepository(Ref ref) {
  if (!ref.watch(appConfigProvider).hasBackend) {
    return const UnavailableTransactionRepository();
  }
  return SupabaseTransactionRepository(ref.watch(supabaseClientProvider));
}

@riverpod
Future<List<Category>> categories(Ref ref) async {
  final household = await ref.watch(currentHouseholdProvider.future);
  if (household == null) return const [];
  return await ref
      .watch(transactionRepositoryProvider)
      .categories(household.id);
}

/// Filters chosen on the movements screen. Kept while the app is open.
@Riverpod(keepAlive: true)
class TransactionFilterState extends _$TransactionFilterState {
  @override
  TransactionFilter build() => const TransactionFilter();

  // A method reads better than a setter at call sites: notifier.set(filter).
  // ignore: use_setters_to_change_properties
  void set(TransactionFilter filter) => state = filter;

  void clear() => state = const TransactionFilter();
}

@riverpod
Future<Transaction?> transactionById(Ref ref, String id) =>
    ref.watch(transactionRepositoryProvider).byId(id);

class TransactionPage {
  const new({required this.items, required this.hasMore});

  final List<Transaction> items;
  final bool hasMore;
}

/// Movements for the current household and filter, loaded page by page.
@riverpod
class TransactionList extends _$TransactionList {
  static const pageSize = 50;
  bool _loadingMore = false;

  @override
  Future<TransactionPage> build() async {
    final household = await ref.watch(currentHouseholdProvider.future);
    final filter = ref.watch(transactionFilterStateProvider);
    if (household == null) {
      return const TransactionPage(items: [], hasMore: false);
    }
    final items = await ref
        .watch(transactionRepositoryProvider)
        .page(household.id, filter, offset: 0, limit: pageSize);
    return TransactionPage(items: items, hasMore: items.length == pageSize);
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (_loadingMore || current == null || !current.hasMore) return;
    final household = ref.read(currentHouseholdProvider).value;
    if (household == null) return;
    _loadingMore = true;
    try {
      final next = await ref
          .read(transactionRepositoryProvider)
          .page(
            household.id,
            ref.read(transactionFilterStateProvider),
            offset: current.items.length,
            limit: pageSize,
          );
      if (!ref.mounted) return;
      state = AsyncData(
        TransactionPage(
          items: [...current.items, ...next],
          hasMore: next.length == pageSize,
        ),
      );
    } finally {
      _loadingMore = false;
    }
  }
}
