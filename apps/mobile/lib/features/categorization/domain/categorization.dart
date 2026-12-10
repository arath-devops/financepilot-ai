/// A merchant the household taught the app: "this merchant is this category".
class CategoryRule {
  const new({
    required this.id,
    required this.merchant,
    required this.categoryId,
    required this.categoryName,
    required this.hits,
    this.categoryIcon,
  });

  factory fromRow(Map<String, dynamic> row) {
    final category = row['categories'] as Map<String, dynamic>?;
    return CategoryRule(
      id: row['id'] as String,
      merchant: row['merchant_pattern'] as String,
      categoryId: row['category_id'] as String,
      categoryName: category?['name'] as String? ?? '',
      categoryIcon: category?['icon'] as String?,
      hits: (row['hits'] as num?)?.toInt() ?? 1,
    );
  }

  final String id;
  final String merchant;
  final String categoryId;
  final String categoryName;
  final String? categoryIcon;

  /// How many times the household confirmed it.
  final int hits;
}

/// How the household's movements got their category (transfers excluded).
class CategorizationStats {
  const new({
    this.total = 0,
    this.byUser = 0,
    this.byRule = 0,
    this.byKeyword = 0,
    this.byAi = 0,
    this.byImport = 0,
    this.pending = 0,
    this.review = 0,
  });

  factory fromJson(Map<String, dynamic> json) {
    int n(String k) => (json[k] as num?)?.toInt() ?? 0;
    return CategorizationStats(
      total: n('total'),
      byUser: n('user'),
      byRule: n('rule'),
      byKeyword: n('keyword'),
      byAi: n('ai'),
      byImport: n('import'),
      pending: n('pending'),
      review: n('review'),
    );
  }

  final int total;
  final int byUser;
  final int byRule;
  final int byKeyword;
  final int byAi;
  final int byImport;

  /// No rule or keyword matched; the AI hasn't seen them yet.
  final int pending;

  /// The AI wasn't sure; they need a person.
  final int review;

  int get automatic => byRule + byKeyword + byAi + byImport;

  /// Share of movements the app categorized on its own, 0..1.
  double get automaticShare => total == 0 ? 0 : automatic / total;

  int get uncategorized => pending + review;
}

class AiRunResult {
  const new({
    required this.processed,
    required this.categorized,
    required this.review,
  });

  final int processed;
  final int categorized;
  final int review;
}

class CategorizationFailure implements Exception {
  const new(this.message, {this.network = false, this.aiUnavailable = false});

  final String message;
  final bool network;

  /// The server has no AI provider key configured.
  final bool aiUnavailable;

  @override
  String toString() => 'CategorizationFailure($message)';
}

abstract interface class CategorizationRepository {
  Future<CategorizationStats> stats(String householdId);

  /// Learned merchants, most used first.
  Future<List<CategoryRule>> rules(String householdId);

  /// Changing a rule re-categorizes its merchant (except manual edits).
  Future<void> updateRule(String ruleId, String categoryId);

  Future<void> deleteRule(String ruleId);

  /// Sends pending movements to the AI in batches of 50 (up to [maxBatches]).
  Future<AiRunResult> runAi(String householdId, {int maxBatches = 10});
}
