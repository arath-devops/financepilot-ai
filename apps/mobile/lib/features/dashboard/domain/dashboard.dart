import 'package:financepilot/core/money/currency.dart';
import 'package:flutter/foundation.dart';

/// Periods offered on the dashboard. Each has a previous one of the same
/// length to compare against (the database computes it).
enum DashboardPeriod {
  thisMonth,
  lastMonth,
  last3Months,
  thisYear;

  (DateTime, DateTime) range(DateTime today) {
    final d = DateTime(today.year, today.month, today.day);
    return switch (this) {
      thisMonth => (DateTime(d.year, d.month), d),
      lastMonth => (
        DateTime(d.year, d.month - 1),
        DateTime(d.year, d.month, 0),
      ),
      last3Months => (DateTime(d.year, d.month - 2), d),
      thisYear => (DateTime(d.year), d),
    };
  }
}

@immutable
class DashboardFilter {
  const new({
    this.period = DashboardPeriod.thisMonth,
    this.memberId,
    this.currency,
  });

  final DashboardPeriod period;

  /// Only accounts owned by this member; null for the whole household.
  final String? memberId;

  /// Display currency; null means the household's base currency.
  final Currency? currency;

  DashboardFilter copyWith({
    DashboardPeriod? period,
    String? Function()? memberId,
    Currency? Function()? currency,
  }) => DashboardFilter(
    period: period ?? this.period,
    memberId: memberId != null ? memberId() : this.memberId,
    currency: currency != null ? currency() : this.currency,
  );

  @override
  bool operator ==(Object other) =>
      other is DashboardFilter &&
      other.period == period &&
      other.memberId == memberId &&
      other.currency == currency;

  @override
  int get hashCode => Object.hash(period, memberId, currency);
}

double _n(Object? v) => (v as num?)?.toDouble() ?? 0;

class DashboardKpis {
  const new({
    required this.balance,
    required this.income,
    required this.expense,
    required this.savings,
    required this.cashFlow,
    required this.netWorth,
    required this.debts,
    required this.investments,
    required this.prevIncome,
    required this.prevExpense,
    this.savingsRate,
  });

  factory fromJson(Map<String, dynamic> j) => DashboardKpis(
    balance: _n(j['balance']),
    income: _n(j['income']),
    expense: _n(j['expense']),
    savings: _n(j['savings']),
    savingsRate: (j['savings_rate'] as num?)?.toDouble(),
    cashFlow: _n(j['cash_flow']),
    netWorth: _n(j['net_worth']),
    debts: _n(j['debts']),
    investments: _n(j['investments']),
    prevIncome: _n(j['prev_income']),
    prevExpense: _n(j['prev_expense']),
  );

  final double balance;
  final double income;
  final double expense;
  final double savings;
  final double? savingsRate;
  final double cashFlow;
  final double netWorth;
  final double debts;
  final double investments;
  final double prevIncome;
  final double prevExpense;
}

class MonthPoint {
  const new({
    required this.month,
    required this.income,
    required this.expense,
    required this.cashFlow,
  });

  final DateTime month;
  final double income;
  final double expense;
  final double cashFlow;
}

class ValuePoint {
  const new(this.month, this.value);

  final DateTime month;
  final double value;
}

class CategorySpend {
  const new({
    required this.name,
    required this.amount,
    required this.share,
    this.slug,
    this.icon,
    this.color,
  });

  final String? slug;

  /// Empty when the movements have no category yet.
  final String name;
  final String? icon;
  final String? color;
  final double amount;
  final double share;
}

/// Current vs previous value for one bucket (a category, a day or a month).
class Compare {
  const new(this.label, this.current, this.previous);

  final String label;
  final double current;
  final double previous;
}

class DashboardData {
  const new({
    required this.currency,
    required this.from,
    required this.to,
    required this.kpis,
    required this.monthly,
    required this.netWorth,
    required this.byCategory,
    required this.categoryCompare,
    required this.daily,
    required this.yearly,
  });

  factory fromJson(Map<String, dynamic> j) {
    List<Map<String, dynamic>> list(String k) =>
        ((j[k] as List<dynamic>?) ?? const []).cast<Map<String, dynamic>>();
    return DashboardData(
      currency: Currency.parse(j['currency'] as String),
      from: DateTime.parse(j['from'] as String),
      to: DateTime.parse(j['to'] as String),
      kpis: DashboardKpis.fromJson(j['kpis'] as Map<String, dynamic>),
      monthly: [
        for (final m in list('monthly'))
          MonthPoint(
            month: DateTime.parse(m['month'] as String),
            income: _n(m['income']),
            expense: _n(m['expense']),
            cashFlow: _n(m['cash_flow']),
          ),
      ],
      netWorth: [
        for (final m in list('net_worth'))
          ValuePoint(DateTime.parse(m['month'] as String), _n(m['value'])),
      ],
      byCategory: [
        for (final c in list('by_category'))
          CategorySpend(
            slug: c['slug'] as String?,
            name: c['name'] as String? ?? '',
            icon: c['icon'] as String?,
            color: c['color'] as String?,
            amount: _n(c['amount']),
            share: _n(c['share']),
          ),
      ],
      categoryCompare: [
        for (final c in list('category_compare'))
          Compare(
            c['name'] as String? ?? '',
            _n(c['current']),
            _n(c['previous']),
          ),
      ],
      daily: [
        for (final d in list('daily'))
          Compare('${d['day']}', _n(d['current']), _n(d['previous'])),
      ],
      yearly: [
        for (final y in list('yearly'))
          Compare('${y['month']}', _n(y['current']), _n(y['previous'])),
      ],
    );
  }

  final Currency currency;
  final DateTime from;
  final DateTime to;
  final DashboardKpis kpis;
  final List<MonthPoint> monthly;
  final List<ValuePoint> netWorth;
  final List<CategorySpend> byCategory;
  final List<Compare> categoryCompare;
  final List<Compare> daily;
  final List<Compare> yearly;
}

class DashboardFailure implements Exception {
  const new(this.message, {this.network = false});

  final String message;
  final bool network;

  @override
  String toString() => 'DashboardFailure($message)';
}

abstract interface class DashboardRepository {
  Future<DashboardData> load(
    String householdId, {
    required DateTime from,
    required DateTime to,
    String? memberId,
    Currency? currency,
  });
}
