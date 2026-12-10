/// What a rule compares. Matches `financial_rules.metric`.
const ruleMetrics = [
  'budget_usage',
  'category_spend_change',
  'goal_progress',
  'account_balance',
  'savings_rate',
];
const ruleOperators = ['>', '>=', '<', '<='];
const ruleActions = ['alert', 'recommendation', 'insight'];

/// Every metric is a ratio (1.0 = 100 %) except the account balance.
bool metricIsRatio(String metric) => metric != 'account_balance';

/// A *condition → action* rule of the rules engine (`financial_rules`).
class FinancialRule {
  const new({
    required this.name,
    required this.metric,
    required this.operator,
    required this.action,
    this.id,
    this.threshold,
    this.description,
    this.enabled = true,
    this.templateKey,
  });

  factory fromRow(Map<String, dynamic> row) => FinancialRule(
    id: row['id'] as String,
    name: row['name'] as String,
    description: row['description'] as String?,
    metric: row['metric'] as String,
    operator: row['operator'] as String,
    threshold: (row['threshold'] as num?)?.toDouble(),
    action: row['action'] as String,
    enabled: row['enabled'] as bool,
    templateKey: row['template_key'] as String?,
  );

  /// Null until saved.
  final String? id;
  final String name;
  final String? description;
  final String metric;
  final String operator;

  /// Null = the engine's default (budget thresholds or the account minimum).
  final double? threshold;
  final String action;
  final bool enabled;

  /// Set on rules copied from a system template.
  final String? templateKey;
}

/// A recommendation or insight the engine left (`insights`).
class Insight {
  const new({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.createdAt,
    this.readAt,
  });

  factory fromRow(Map<String, dynamic> row) => Insight(
    id: row['id'] as String,
    kind: row['kind'] as String,
    title: row['title'] as String,
    body: row['body'] as String,
    createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
    readAt: row['read_at'] == null
        ? null
        : DateTime.parse(row['read_at'] as String).toLocal(),
  );

  final String id;

  /// `recommendation` or `insight`.
  final String kind;
  final String title;
  final String body;
  final DateTime createdAt;
  final DateTime? readAt;

  bool get unread => readAt == null;
}

class RuleFailure implements Exception {
  const new(this.message, {this.network = false});

  final String message;
  final bool network;

  @override
  String toString() => 'RuleFailure($message)';
}

abstract interface class RuleRepository {
  /// The household's rules (template copies included), by name.
  Future<List<FinancialRule>> rules(String householdId);

  /// Inserts when [rule] has no id, otherwise updates its editable fields.
  Future<void> save(String householdId, FinancialRule rule);

  Future<void> setEnabled(String id, {required bool enabled});

  Future<void> delete(String id);

  /// Latest recommendations and insights the user can see, newest first.
  Future<List<Insight>> insights(String householdId, {int limit = 50});

  /// Marks every unread insight as read.
  Future<void> markInsightsRead(String householdId);
}
