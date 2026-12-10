import 'package:financepilot/core/money/currency.dart';

/// A savings goal as `v_goals` returns it (the server computes progress).
class Goal {
  const new({
    required this.id,
    required this.name,
    required this.currency,
    required this.targetAmount,
    required this.currentAmount,
    required this.progress,
    this.targetDate,
    this.monthlyNeeded,
    this.estimatedDate,
    this.completed = false,
  });

  factory fromRow(Map<String, dynamic> row) {
    DateTime? date(String k) =>
        row[k] == null ? null : DateTime.parse(row[k] as String);
    return Goal(
      id: row['id'] as String,
      name: row['name'] as String,
      currency: Currency.parse(row['currency'] as String),
      targetAmount: (row['target_amount'] as num).toDouble(),
      currentAmount: (row['current_amount'] as num).toDouble(),
      progress: (row['progress'] as num).toDouble(),
      targetDate: date('target_date'),
      monthlyNeeded: (row['monthly_needed'] as num?)?.toDouble(),
      estimatedDate: date('estimated_date'),
      completed: row['completed_at'] != null,
    );
  }

  final String id;
  final String name;
  final Currency currency;
  final double targetAmount;
  final double currentAmount;

  /// 0..1.
  final double progress;
  final DateTime? targetDate;

  /// What to save each month to arrive by [targetDate].
  final double? monthlyNeeded;

  /// When it will be reached at the current pace.
  final DateTime? estimatedDate;
  final bool completed;
}

class GoalDraft {
  const new({
    required this.name,
    required this.targetAmount,
    required this.currency,
    this.targetDate,
    this.isPrivate = false,
  });

  final String name;
  final double targetAmount;
  final Currency currency;
  final DateTime? targetDate;
  final bool isPrivate;
}

class GoalFailure implements Exception {
  const new(this.message);

  final String message;

  @override
  String toString() => 'GoalFailure($message)';
}

abstract interface class GoalRepository {
  Future<List<Goal>> list(String householdId);

  Future<void> create(String householdId, GoalDraft draft);

  /// Negative [amount] is a withdrawal.
  Future<void> contribute(String householdId, String goalId, double amount);

  Future<void> delete(String id);
}
