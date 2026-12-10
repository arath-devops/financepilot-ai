import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/features/debts/domain/debt.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseDebtRepository implements DebtRepository {
  const new(this._client);

  final SupabaseClient _client;

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw DebtFailure(e.message);
    }
  }

  @override
  Future<List<Debt>> list(String householdId) => _guard(() async {
    final rows = await _client
        .from('debts')
        .select(
          'id, name, type, currency, balance, annual_rate, minimum_payment, due_day, visibility',
        )
        .eq('household_id', householdId)
        .order('balance', ascending: false);
    return [for (final r in rows) Debt.fromRow(r)];
  });

  @override
  Future<DebtPlan> plan(
    String householdId,
    DebtStrategy strategy,
    double extra,
  ) => _guard(() async {
    final json = await _client.rpc<Map<String, dynamic>>(
      'debt_plan',
      params: {
        'p_household': householdId,
        'p_strategy': strategy.name,
        'p_extra': extra,
      },
    );
    return DebtPlan.fromJson(json);
  });

  @override
  Future<void> save(String householdId, Debt debt) => _guard(() async {
    if (debt.id != null) {
      await _client.from('debts').update(debt.toRow()).eq('id', debt.id!);
      return;
    }
    await _client.from('debts').insert({
      ...debt.toRow(),
      'household_id': householdId,
      'owner_id': _client.auth.currentUser?.id,
    });
  });

  @override
  Future<void> delete(String id) =>
      _guard(() => _client.from('debts').delete().eq('id', id));
}

/// Used when the app runs without a backend (no dart-define config).
class UnavailableDebtRepository implements DebtRepository {
  const new();

  @override
  Future<List<Debt>> list(String householdId) async => const [];

  @override
  Future<DebtPlan> plan(
    String householdId,
    DebtStrategy strategy,
    double extra,
  ) async =>
      const DebtPlan(currency: Currency.mxn, totalInterest: 0, items: []);

  @override
  Future<void> save(String householdId, Debt debt) async {}

  @override
  Future<void> delete(String id) async {}
}
