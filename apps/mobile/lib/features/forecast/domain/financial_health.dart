/// Cash-flow forecast and financial score as the server stores them
/// (`forecasts`, `financial_scores`). The app only draws them.
class Forecast {
  const new({
    required this.horizonDays,
    required this.scenario,
    required this.points,
    required this.historyMonths,
    required this.monthlyIncome,
    required this.monthlyExpense,
    this.negativeOn,
  });

  factory fromRow(Map<String, dynamic> row) => Forecast(
    horizonDays: row['horizon_days'] as int,
    scenario: row['scenario'] as String,
    points: [
      for (final p in (row['series'] as List).cast<Map<String, dynamic>>())
        (DateTime.parse(p['date'] as String), (p['balance'] as num).toDouble()),
    ],
    historyMonths: row['history_months'] as int,
    monthlyIncome: (row['monthly_income'] as num).toDouble(),
    monthlyExpense: (row['monthly_expense'] as num).toDouble(),
    negativeOn: row['negative_on'] == null
        ? null
        : DateTime.parse(row['negative_on'] as String),
  );

  /// 90, 180 or 365.
  final int horizonDays;

  /// conservative, probable or optimistic.
  final String scenario;

  /// One point per month, starting today.
  final List<(DateTime, double)> points;

  /// Fewer than 3 = not enough history.
  final int historyMonths;
  final double monthlyIncome;
  final double monthlyExpense;

  /// First day the balance would hit zero within the horizon.
  final DateTime? negativeOn;
}

class ScoreComponent {
  const new({required this.key, required this.weight, this.points});

  /// savings_rate, emergency_fund, debt_load, credit_use,
  /// budget_adherence, income_stability or goals.
  final String key;
  final int weight;

  /// Null when there is no data for it (it doesn't count).
  final double? points;
}

class FinancialScore {
  const new({required this.score, required this.on, required this.components});

  factory fromRow(Map<String, dynamic> row) => FinancialScore(
    score: row['score'] as int,
    on: DateTime.parse(row['computed_on'] as String),
    components: [
      for (final MapEntry(:key, :value)
          in (row['components'] as Map<String, dynamic>)
              .cast<String, Map<String, dynamic>>()
              .entries)
        ScoreComponent(
          key: key,
          weight: (value['weight'] as num).toInt(),
          points: (value['points'] as num?)?.toDouble(),
        ),
    ]..sort((a, b) => b.weight.compareTo(a.weight)),
  );

  final int score;
  final DateTime on;
  final List<ScoreComponent> components;
}

class FinancialHealth {
  const new({this.forecasts = const [], this.scores = const []});

  final List<Forecast> forecasts;

  /// Newest first (up to 30 days).
  final List<FinancialScore> scores;
}

class FinancialHealthFailure implements Exception {
  const new(this.message);

  final String message;

  @override
  String toString() => 'FinancialHealthFailure($message)';
}

abstract interface class FinancialHealthRepository {
  /// Recomputes today's forecast and score, then reads them.
  Future<FinancialHealth> load(String householdId);
}
