import 'package:financepilot/features/subscriptions/domain/subscription.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseSubscriptionRepository implements SubscriptionRepository {
  const new(this._client);

  final SupabaseClient _client;

  @override
  Future<List<Subscription>> list(String householdId) async {
    try {
      final rows = await _client
          .from('subscriptions')
          .select(
            'id, name, amount, currency, frequency, annual_cost, status, next_charge_date',
          )
          .eq('household_id', householdId)
          .order('annual_cost', ascending: false);
      return [for (final r in rows) Subscription.fromRow(r)];
    } on PostgrestException catch (e) {
      throw SubscriptionFailure(e.message);
    }
  }

  @override
  Future<void> setStatus(String id, SubscriptionStatus status) async {
    try {
      await _client
          .from('subscriptions')
          .update({'status': status.name})
          .eq('id', id);
    } on PostgrestException catch (e) {
      throw SubscriptionFailure(e.message);
    }
  }
}

/// Used when the app runs without a backend (no dart-define config).
class UnavailableSubscriptionRepository implements SubscriptionRepository {
  const new();

  @override
  Future<List<Subscription>> list(String householdId) async => const [];

  @override
  Future<void> setStatus(String id, SubscriptionStatus status) async {}
}
