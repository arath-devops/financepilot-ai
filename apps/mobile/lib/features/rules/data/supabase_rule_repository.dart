import 'package:financepilot/features/rules/domain/rule.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseRuleRepository implements RuleRepository {
  const new(this._client);

  final SupabaseClient _client;

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on PostgrestException catch (e) {
      throw RuleFailure(e.message);
    } on Object catch (e) {
      final text = '$e';
      throw RuleFailure(
        text,
        network:
            text.contains('SocketException') ||
            text.contains('ClientException') ||
            text.contains('Failed host lookup'),
      );
    }
  }

  @override
  Future<List<FinancialRule>> rules(String householdId) => _guard(() async {
    final rows = await _client
        .from('financial_rules')
        .select(
          'id, name, description, metric, operator, threshold, action, '
          'enabled, template_key',
        )
        .eq('household_id', householdId)
        .order('name');
    return [for (final r in rows) FinancialRule.fromRow(r)];
  });

  @override
  Future<void> save(String householdId, FinancialRule rule) => _guard(() async {
    final fields = {
      'name': rule.name,
      'metric': rule.metric,
      'operator': rule.operator,
      'threshold': rule.threshold,
      'action': rule.action,
      'enabled': rule.enabled,
    };
    if (rule.id == null) {
      await _client.from('financial_rules').insert({
        ...fields,
        'household_id': householdId,
      });
    } else {
      // metric isn't updatable: changing it would orphan the rule's params.
      await _client
          .from('financial_rules')
          .update(fields..remove('metric'))
          .eq('id', rule.id!);
    }
  });

  @override
  Future<void> setEnabled(String id, {required bool enabled}) => _guard(
    () => _client
        .from('financial_rules')
        .update({'enabled': enabled})
        .eq('id', id),
  );

  @override
  Future<void> delete(String id) =>
      _guard(() => _client.from('financial_rules').delete().eq('id', id));

  @override
  Future<List<Insight>> insights(String householdId, {int limit = 50}) =>
      _guard(() async {
        final rows = await _client
            .from('insights')
            .select('id, kind, title, body, created_at, read_at')
            .eq('household_id', householdId)
            .order('created_at', ascending: false)
            .limit(limit);
        return [for (final r in rows) Insight.fromRow(r)];
      });

  @override
  Future<void> markInsightsRead(String householdId) => _guard(
    () => _client
        .from('insights')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('household_id', householdId)
        .isFilter('read_at', null),
  );
}

/// Used when the app runs without a backend (no dart-define config).
class UnavailableRuleRepository implements RuleRepository {
  const new();

  @override
  Future<List<FinancialRule>> rules(String householdId) async => const [];

  @override
  Future<void> save(String householdId, FinancialRule rule) async {}

  @override
  Future<void> setEnabled(String id, {required bool enabled}) async {}

  @override
  Future<void> delete(String id) async {}

  @override
  Future<List<Insight>> insights(String householdId, {int limit = 50}) async =>
      const [];

  @override
  Future<void> markInsightsRead(String householdId) async {}
}
