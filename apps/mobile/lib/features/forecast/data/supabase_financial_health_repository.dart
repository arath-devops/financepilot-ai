import 'package:financepilot/features/forecast/domain/financial_health.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseFinancialHealthRepository implements FinancialHealthRepository {
  const new(this._client);

  final SupabaseClient _client;

  @override
  Future<FinancialHealth> load(String householdId) async {
    try {
      await _client.rpc<void>(
        'refresh_financial_health',
        params: {'p_household': householdId},
      );
      final forecasts = await _client
          .from('forecasts')
          .select(
            'horizon_days, scenario, series, negative_on, history_months, monthly_income, monthly_expense',
          )
          .eq('household_id', householdId);
      final scores = await _client
          .from('financial_scores')
          .select('score, computed_on, components')
          .eq('household_id', householdId)
          .isFilter('user_id', null)
          .order('computed_on', ascending: false)
          .limit(30);
      return FinancialHealth(
        forecasts: [for (final r in forecasts) Forecast.fromRow(r)],
        scores: [for (final r in scores) FinancialScore.fromRow(r)],
      );
    } on PostgrestException catch (e) {
      throw FinancialHealthFailure(e.message);
    }
  }
}

/// Used when the app runs without a backend (no dart-define config).
class UnavailableFinancialHealthRepository
    implements FinancialHealthRepository {
  const new();

  @override
  Future<FinancialHealth> load(String householdId) async =>
      const FinancialHealth();
}
