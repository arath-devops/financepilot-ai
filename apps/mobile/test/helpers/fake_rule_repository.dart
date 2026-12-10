import 'package:financepilot/features/rules/domain/rule.dart';

class FakeRuleRepository implements RuleRepository {
  new({List<FinancialRule>? rules, List<Insight>? insights})
    : items = [...?rules],
      insightItems = [...?insights];

  List<FinancialRule> items;
  List<Insight> insightItems;
  final calls = <String>[];
  FinancialRule? saved;

  @override
  Future<List<FinancialRule>> rules(String householdId) async => [...items];

  @override
  Future<void> save(String householdId, FinancialRule rule) async {
    calls.add('save:${rule.id ?? 'new'}');
    saved = rule;
  }

  @override
  Future<void> setEnabled(String id, {required bool enabled}) async =>
      calls.add('enabled:$id:$enabled');

  @override
  Future<void> delete(String id) async => calls.add('delete:$id');

  @override
  Future<List<Insight>> insights(String householdId, {int limit = 50}) async =>
      [...insightItems];

  @override
  Future<void> markInsightsRead(String householdId) async =>
      calls.add('read:all');
}
