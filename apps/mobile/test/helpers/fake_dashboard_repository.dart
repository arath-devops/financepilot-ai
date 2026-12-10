import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/features/dashboard/domain/dashboard.dart';

/// Returns the same figures as the pgTAP reference test (10_dashboard).
class FakeDashboardRepository implements DashboardRepository {
  final calls = <String>[];

  static Map<String, dynamic> sample({String currency = 'MXN'}) => {
    'currency': currency,
    'from': '2026-11-01',
    'to': '2026-11-30',
    'kpis': {
      'balance': 12000,
      'income': 20000,
      'expense': 2500,
      'savings': 17500,
      'savings_rate': 0.875,
      'cash_flow': 15800,
      'net_worth': 14000,
      'debts': 3000,
      'investments': 5000,
      'prev_income': 18000,
      'prev_expense': 1000,
    },
    'monthly': [
      for (var m = 12; m <= 23; m++)
        {
          'month':
              '${2025 + m ~/ 12}-${(m % 12 + 1).toString().padLeft(2, '0')}-01',
          'income': m == 22 ? 20000 : 0,
          'expense': m == 22 ? 2500 : 0,
          'cash_flow': m == 22 ? 15800 : -100,
        },
    ],
    'net_worth': [
      for (var m = 12; m <= 23; m++)
        {
          'month':
              '${2025 + m ~/ 12}-${(m % 12 + 1).toString().padLeft(2, '0')}-01',
          'value': 1000.0 * m,
        },
    ],
    'by_category': [
      {
        'slug': 'supermercado',
        'name': 'Supermercado',
        'icon': 'shopping_cart',
        'amount': 1500,
        'share': 0.6,
      },
      {'slug': null, 'name': null, 'amount': 1000, 'share': 0.4},
    ],
    'category_compare': [
      {
        'slug': 'supermercado',
        'name': 'Supermercado',
        'current': 1500,
        'previous': 1000,
      },
    ],
    'daily': [
      for (var d = 0; d < 30; d++)
        {'day': d, 'current': d * 80, 'previous': d * 30},
    ],
    'yearly': [
      for (var m = 1; m <= 12; m++)
        {'month': m, 'current': m == 11 ? 2500 : 0, 'previous': 100},
    ],
  };

  @override
  Future<DashboardData> load(
    String householdId, {
    required DateTime from,
    required DateTime to,
    String? memberId,
    Currency? currency,
  }) async {
    calls.add(
      '${from.toIso8601String().substring(0, 10)}..'
      '${to.toIso8601String().substring(0, 10)} '
      '${memberId ?? 'all'} ${currency?.code ?? 'base'}',
    );
    return DashboardData.fromJson(sample(currency: currency?.code ?? 'MXN'));
  }
}
