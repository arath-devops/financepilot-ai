import 'package:financepilot/features/goals/domain/goal.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseGoalRepository implements GoalRepository {
  const new(this._client);

  final SupabaseClient _client;

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw GoalFailure(e.message);
    }
  }

  @override
  Future<List<Goal>> list(String householdId) => _guard(() async {
    final rows = await _client
        .from('v_goals')
        .select(
          'id, name, currency, target_amount, current_amount, progress, target_date, monthly_needed, estimated_date, completed_at',
        )
        .eq('household_id', householdId)
        .order('created_at');
    return [for (final r in rows) Goal.fromRow(r)];
  });

  @override
  Future<void> create(String householdId, GoalDraft draft) => _guard(
    () => _client.from('goals').insert({
      'household_id': householdId,
      'owner_id': _client.auth.currentUser?.id,
      'name': draft.name,
      'target_amount': draft.targetAmount,
      'currency': draft.currency.code,
      'target_date': draft.targetDate?.toIso8601String().substring(0, 10),
      'visibility': draft.isPrivate ? 'private' : 'household',
    }),
  );

  @override
  Future<void> contribute(String householdId, String goalId, double amount) =>
      _guard(
        () => _client.from('goal_contributions').insert({
          'goal_id': goalId,
          'household_id': householdId,
          'amount': amount,
          'created_by': _client.auth.currentUser?.id,
        }),
      );

  @override
  Future<void> delete(String id) =>
      _guard(() => _client.from('goals').delete().eq('id', id));
}

/// Used when the app runs without a backend (no dart-define config).
class UnavailableGoalRepository implements GoalRepository {
  const new();

  @override
  Future<List<Goal>> list(String householdId) async => const [];

  @override
  Future<void> create(String householdId, GoalDraft draft) async {}

  @override
  Future<void> contribute(
    String householdId,
    String goalId,
    double amount,
  ) async {}

  @override
  Future<void> delete(String id) async {}
}
