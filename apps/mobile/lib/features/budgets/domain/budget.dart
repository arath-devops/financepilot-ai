import 'package:financepilot/core/money/currency.dart';

enum BudgetPeriod { weekly, monthly, yearly }

/// ok: under the first threshold; warning: past it; over: spent more than available.
enum BudgetHealth { ok, warning, over }

/// A budget and how it is going in its current period (`budget_status`).
class Budget {
  const new({
    required this.id,
    required this.categoryId,
    required this.categoryName,
    required this.period,
    required this.amount,
    required this.currency,
    required this.from,
    required this.to,
    required this.spent,
    required this.available,
    required this.ratio,
    required this.health,
    this.categorySlug = '',
    this.categoryIcon,
    this.categoryColor,
    this.memberId,
    this.carried = 0,
    this.projected = 0,
    this.daysLeft = 0,
    this.rollover = false,
    this.thresholds = const [0.8, 0.9, 1],
  });

  factory fromJson(Map<String, dynamic> json) {
    double n(String k) => (json[k] as num?)?.toDouble() ?? 0;
    return Budget(
      id: json['id'] as String,
      categoryId: json['category_id'] as String,
      categoryName: json['name'] as String? ?? '',
      categorySlug: json['slug'] as String? ?? '',
      categoryIcon: json['icon'] as String?,
      categoryColor: json['color'] as String?,
      memberId: json['member_id'] as String?,
      period: BudgetPeriod.values.byName(json['period'] as String),
      amount: n('amount'),
      currency: Currency.parse(json['currency'] as String),
      from: DateTime.parse(json['from'] as String),
      to: DateTime.parse(json['to'] as String),
      spent: n('spent'),
      carried: n('carried'),
      available: n('available'),
      ratio: n('ratio'),
      projected: n('projected'),
      daysLeft: (json['days_left'] as num?)?.toInt() ?? 0,
      health: BudgetHealth.values.byName(json['status'] as String),
      rollover: json['rollover'] as bool? ?? false,
      thresholds: [
        for (final t in json['thresholds'] as List? ?? const [])
          (t as num).toDouble(),
      ],
    );
  }

  final String id;
  final String categoryId;
  final String categoryName;
  final String categorySlug;
  final String? categoryIcon;
  final String? categoryColor;

  /// Null when the budget is for the whole household.
  final String? memberId;
  final BudgetPeriod period;

  /// The limit the user set.
  final double amount;
  final Currency currency;
  final DateTime from;
  final DateTime to;
  final double spent;

  /// Left over from the previous period (only with rollover).
  final double carried;

  /// amount + carried.
  final double available;

  /// spent / available.
  final double ratio;

  /// What the period would end at if spending keeps its current pace.
  final double projected;
  final int daysLeft;
  final BudgetHealth health;
  final bool rollover;
  final List<double> thresholds;

  double get remaining => available - spent;

  /// The pace says it will end over the limit, although it isn't yet.
  bool get trendingOver => health != BudgetHealth.over && projected > available;
}

/// What the form sends; [id] null creates a new budget.
class BudgetDraft {
  const new({
    required this.categoryId,
    required this.amount,
    required this.currency,
    this.id,
    this.memberId,
    this.period = BudgetPeriod.monthly,
    this.rollover = false,
  });

  final String? id;
  final String categoryId;
  final String? memberId;
  final double amount;
  final Currency currency;
  final BudgetPeriod period;
  final bool rollover;

  Map<String, dynamic> toRow(String householdId) => {
    'household_id': householdId,
    'category_id': categoryId,
    'member_id': memberId,
    'amount': amount,
    'currency': currency.code,
    'period': period.name,
    'rollover': rollover,
  };
}

class BudgetFailure implements Exception {
  const new(this.message, {this.network = false, this.duplicate = false});

  final String message;
  final bool network;

  /// There is already a budget for that category, person and period.
  final bool duplicate;

  @override
  String toString() => 'BudgetFailure($message)';
}

abstract interface class BudgetRepository {
  /// Every budget of the household, most exhausted first.
  Future<List<Budget>> status(String householdId);

  Future<void> save(String householdId, BudgetDraft draft);

  Future<void> delete(String budgetId);
}
