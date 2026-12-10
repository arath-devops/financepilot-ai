import 'package:financepilot/core/money/currency.dart';

/// Values match the `debt_type` enum in Postgres.
enum DebtType {
  creditCard('credit_card'),
  personalLoan('personal_loan'),
  mortgage('mortgage'),
  autoLoan('auto_loan'),
  studentLoan('student_loan'),
  other('other');

  new(this.db);

  final String db;

  static DebtType parse(String v) => values.firstWhere((t) => t.db == v);
}

/// avalanche: highest rate first. snowball: smallest balance first.
enum DebtStrategy { avalanche, snowball }

class Debt {
  const new({
    required this.id,
    required this.name,
    required this.type,
    required this.currency,
    required this.balance,
    required this.annualRate,
    required this.minimumPayment,
    this.dueDay,
    this.isPrivate = false,
  });

  factory fromRow(Map<String, dynamic> row) => Debt(
    id: row['id'] as String,
    name: row['name'] as String,
    type: DebtType.parse(row['type'] as String),
    currency: Currency.parse(row['currency'] as String),
    balance: (row['balance'] as num).toDouble(),
    annualRate: (row['annual_rate'] as num).toDouble(),
    minimumPayment: (row['minimum_payment'] as num).toDouble(),
    dueDay: row['due_day'] as int?,
    isPrivate: row['visibility'] == 'private',
  );

  /// Null [id] creates a new debt.
  final String? id;
  final String name;
  final DebtType type;
  final Currency currency;
  final double balance;

  /// 0.45 = 45 % a year.
  final double annualRate;
  final double minimumPayment;
  final int? dueDay;
  final bool isPrivate;

  Map<String, dynamic> toRow() => {
    'name': name,
    'type': type.db,
    'currency': currency.code,
    'balance': balance,
    'annual_rate': annualRate,
    'minimum_payment': minimumPayment,
    'due_day': dueDay,
    'visibility': isPrivate ? 'private' : 'household',
  };
}

/// One debt inside the payoff plan (see `debt_plan` in API.md).
class DebtPlanItem {
  const new({
    required this.id,
    required this.priority,
    required this.recommendedPayment,
    this.payoffDate,
  });

  factory fromJson(Map<String, dynamic> j) => DebtPlanItem(
    id: j['id'] as String,
    priority: j['priority'] as int,
    recommendedPayment: (j['recommended_payment'] as num).toDouble(),
    payoffDate: j['months'] == null
        ? null
        : DateTime.parse(j['payoff_date'] as String),
  );

  final String id;
  final int priority;
  final double recommendedPayment;

  /// Null when the payments never cover the interest.
  final DateTime? payoffDate;
}

class DebtPlan {
  const new({
    required this.currency,
    required this.totalInterest,
    required this.items,
    this.months,
  });

  factory fromJson(Map<String, dynamic> j) => DebtPlan(
    currency: Currency.parse(j['currency'] as String),
    totalInterest: (j['total_interest'] as num).toDouble(),
    months: j['months'] as int?,
    items: [
      for (final d in j['debts'] as List)
        DebtPlanItem.fromJson(d as Map<String, dynamic>),
    ],
  );

  final Currency currency;
  final double totalInterest;

  /// Months until every debt is paid; null if some never ends.
  final int? months;
  final List<DebtPlanItem> items;
}

class DebtFailure implements Exception {
  const new(this.message);

  final String message;

  @override
  String toString() => 'DebtFailure($message)';
}

abstract interface class DebtRepository {
  Future<List<Debt>> list(String householdId);

  Future<DebtPlan> plan(
    String householdId,
    DebtStrategy strategy,
    double extra,
  );

  Future<void> save(String householdId, Debt debt);

  Future<void> delete(String id);
}
