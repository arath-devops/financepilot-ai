import 'package:financepilot/features/transactions/domain/transaction.dart';

abstract interface class TransactionRepository {
  /// One page of movements, newest first.
  Future<List<Transaction>> page(
    String householdId,
    TransactionFilter filter, {
    required int offset,
    required int limit,
  });

  Future<Transaction?> byId(String id);

  /// System categories plus the household's own.
  Future<List<Category>> categories(String householdId);

  Future<void> create(String householdId, TransactionDraft draft);

  Future<void> update(String id, TransactionDraft draft);

  /// Deleting one side of a transfer deletes both.
  Future<void> delete(String id);

  Future<void> transfer(TransferDraft draft);
}
