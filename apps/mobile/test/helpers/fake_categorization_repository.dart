import 'package:financepilot/features/categorization/domain/categorization.dart';

class FakeCategorizationRepository implements CategorizationRepository {
  new({
    this.statsValue = const CategorizationStats(),
    List<CategoryRule>? rules,
    this.aiResult,
    this.aiError,
  }) : ruleList = rules ?? [];

  CategorizationStats statsValue;
  final List<CategoryRule> ruleList;
  final AiRunResult? aiResult;
  final CategorizationFailure? aiError;
  final updates = <(String, String)>[];
  int aiRuns = 0;

  @override
  Future<CategorizationStats> stats(String householdId) async => statsValue;

  @override
  Future<List<CategoryRule>> rules(String householdId) async => [...ruleList];

  @override
  Future<void> updateRule(String ruleId, String categoryId) async =>
      updates.add((ruleId, categoryId));

  @override
  Future<void> deleteRule(String ruleId) async =>
      ruleList.removeWhere((r) => r.id == ruleId);

  @override
  Future<AiRunResult> runAi(String householdId, {int maxBatches = 10}) async {
    aiRuns++;
    if (aiError case final e?) throw e;
    statsValue = const CategorizationStats(total: 10, byKeyword: 6, byAi: 3);
    return aiResult ??
        const AiRunResult(processed: 4, categorized: 3, review: 1);
  }
}
