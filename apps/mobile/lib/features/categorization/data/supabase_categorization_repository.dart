import 'package:financepilot/features/categorization/domain/categorization.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseCategorizationRepository implements CategorizationRepository {
  const new(this._client);

  final SupabaseClient _client;

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on CategorizationFailure {
      rethrow;
    } on PostgrestException catch (e) {
      throw CategorizationFailure(e.message);
    } on FunctionException catch (e) {
      throw CategorizationFailure(
        '${e.status} ${e.details}',
        aiUnavailable: e.status == 503,
      );
    } on Object catch (e) {
      final text = '$e';
      throw CategorizationFailure(
        text,
        network:
            text.contains('SocketException') ||
            text.contains('ClientException') ||
            text.contains('Failed host lookup'),
      );
    }
  }

  @override
  Future<CategorizationStats> stats(String householdId) => _guard(() async {
    final data = await _client.rpc<Map<String, dynamic>>(
      'categorization_stats',
      params: {'p_household': householdId},
    );
    return CategorizationStats.fromJson(data);
  });

  @override
  Future<List<CategoryRule>> rules(String householdId) => _guard(() async {
    final rows = await _client
        .from('categorization_rules')
        .select(
          'id, merchant_pattern, category_id, hits, categories(name, icon)',
        )
        .eq('household_id', householdId)
        .order('hits', ascending: false)
        .order('updated_at', ascending: false);
    return [for (final r in rows) CategoryRule.fromRow(r)];
  });

  @override
  Future<void> updateRule(String ruleId, String categoryId) => _guard(() async {
    final updated = await _client
        .from('categorization_rules')
        .update({'category_id': categoryId})
        .eq('id', ruleId)
        .select('id');
    if (updated.isEmpty) throw const CategorizationFailure('not allowed');
  });

  @override
  Future<void> deleteRule(String ruleId) => _guard(() async {
    final deleted = await _client
        .from('categorization_rules')
        .delete()
        .eq('id', ruleId)
        .select('id');
    if (deleted.isEmpty) throw const CategorizationFailure('not allowed');
  });

  @override
  Future<AiRunResult> runAi(String householdId, {int maxBatches = 10}) =>
      _guard(() async {
        var processed = 0;
        var categorized = 0;
        var review = 0;
        for (var i = 0; i < maxBatches; i++) {
          final res = await _client.functions.invoke(
            'categorize',
            body: {'household_id': householdId},
          );
          final data = res.data as Map<String, dynamic>;
          processed += (data['processed'] as num).toInt();
          categorized += (data['categorized'] as num? ?? 0).toInt();
          review += (data['review'] as num? ?? 0).toInt();
          if (data['more'] != true) break;
        }
        return AiRunResult(
          processed: processed,
          categorized: categorized,
          review: review,
        );
      });
}

/// Used when the app runs without a backend (no dart-define config).
class UnavailableCategorizationRepository implements CategorizationRepository {
  const new();

  static const _failure = CategorizationFailure(
    'backend not configured',
    network: true,
  );

  @override
  Future<CategorizationStats> stats(String householdId) async =>
      const CategorizationStats();

  @override
  Future<List<CategoryRule>> rules(String householdId) async => const [];

  @override
  Future<void> updateRule(String ruleId, String categoryId) async =>
      throw _failure;

  @override
  Future<void> deleteRule(String ruleId) async => throw _failure;

  @override
  Future<AiRunResult> runAi(String householdId, {int maxBatches = 10}) async =>
      throw _failure;
}
