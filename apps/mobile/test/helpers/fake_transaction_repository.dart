import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/features/transactions/domain/transaction.dart';
import 'package:financepilot/features/transactions/domain/transaction_repository.dart';

/// In-memory movements. Records every call and the last filter used.
class FakeTransactionRepository implements TransactionRepository {
  new([List<Transaction>? items]) : items = [...?items];

  final List<Transaction> items;
  final calls = <String>[];
  TransactionFilter? lastFilter;

  static const groceries = Category(
    id: 'c1',
    name: 'Supermercado',
    slug: 'supermercado',
    kind: TxDirection.expense,
    icon: 'shopping_cart',
  );
  static const salary = Category(
    id: 'c2',
    name: 'Ingresos',
    slug: 'ingresos',
    kind: TxDirection.income,
    icon: 'payments',
  );

  static Transaction build({
    required String id,
    required String description,
    required double signed,
    DateTime? postedAt,
    String accountId = 'a1',
    String accountName = 'Nómina',
    String? transferGroup,
  }) => Transaction(
    id: id,
    accountId: accountId,
    accountName: accountName,
    postedAt: postedAt ?? DateTime.now(),
    description: description,
    direction: transferGroup != null
        ? TxDirection.transfer
        : (signed < 0 ? TxDirection.expense : TxDirection.income),
    amount: signed.abs(),
    currency: Currency.mxn,
    signedAmount: signed,
    transferGroup: transferGroup,
  );

  @override
  Future<List<Transaction>> page(
    String householdId,
    TransactionFilter filter, {
    required int offset,
    required int limit,
  }) async {
    lastFilter = filter;
    final q = filter.query.toLowerCase();
    return items
        .where((t) => q.isEmpty || t.description.toLowerCase().contains(q))
        .where(
          (t) => filter.direction == null || t.direction == filter.direction,
        )
        .skip(offset)
        .take(limit)
        .toList();
  }

  @override
  Future<Transaction?> byId(String id) async =>
      items.where((t) => t.id == id).firstOrNull;

  @override
  Future<List<Category>> categories(String householdId) async => const [
    groceries,
    salary,
  ];

  @override
  Future<void> create(String householdId, TransactionDraft draft) async {
    calls.add(
      'create:${draft.accountId}:${draft.direction.name}:${draft.amount}:'
      '${draft.description}:${draft.categoryId}',
    );
    items.insert(
      0,
      build(
        id: 't${items.length + 1}',
        description: draft.description,
        signed: draft.direction == TxDirection.expense
            ? -draft.amount
            : draft.amount,
      ),
    );
  }

  @override
  Future<void> update(String id, TransactionDraft draft) async {
    calls.add('update:$id:${draft.amount}:${draft.description}');
  }

  @override
  Future<void> delete(String id) async {
    calls.add('delete:$id');
    items.removeWhere((t) => t.id == id);
  }

  @override
  Future<void> transfer(TransferDraft draft) async {
    calls.add(
      'transfer:${draft.fromAccountId}:${draft.toAccountId}:${draft.amount}',
    );
  }
}
