import 'package:financepilot/features/budgets/domain/budget.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseBudgetRepository implements BudgetRepository {
  const new(this._client);

  final SupabaseClient _client;

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on BudgetFailure {
      rethrow;
    } on PostgrestException catch (e) {
      throw BudgetFailure(e.message, duplicate: e.code == '23505');
    } on Object catch (e) {
      final text = '$e';
      throw BudgetFailure(
        text,
        network:
            text.contains('SocketException') ||
            text.contains('ClientException') ||
            text.contains('Failed host lookup'),
      );
    }
  }

  @override
  Future<List<Budget>> status(String householdId) => _guard(() async {
    final data = await _client.rpc<List<dynamic>>(
      'budget_status',
      params: {'p_household': householdId},
    );
    return [for (final b in data) Budget.fromJson(b as Map<String, dynamic>)];
  });

  @override
  Future<void> save(String householdId, BudgetDraft draft) => _guard(() async {
    final row = draft.toRow(householdId);
    final saved = draft.id == null
        ? await _client.from('budgets').insert(row).select('id')
        : await _client
              .from('budgets')
              .update(row)
              .eq('id', draft.id!)
              .select('id');
    if (saved.isEmpty) throw const BudgetFailure('not allowed');
  });

  @override
  Future<void> delete(String budgetId) => _guard(() async {
    final deleted = await _client
        .from('budgets')
        .delete()
        .eq('id', budgetId)
        .select('id');
    if (deleted.isEmpty) throw const BudgetFailure('not allowed');
  });
}

/// Used when the app runs without a backend (no dart-define config).
class UnavailableBudgetRepository implements BudgetRepository {
  const new();

  static const _failure = BudgetFailure(
    'backend not configured',
    network: true,
  );

  @override
  Future<List<Budget>> status(String householdId) async => const [];

  @override
  Future<void> save(String householdId, BudgetDraft draft) async =>
      throw _failure;

  @override
  Future<void> delete(String budgetId) async => throw _failure;
}
