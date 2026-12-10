import 'package:financepilot/features/forecast/domain/financial_health.dart';

class FakeFinancialHealthRepository implements FinancialHealthRepository {
  new([this.health = const FinancialHealth()]);

  FinancialHealth health;
  int loads = 0;

  @override
  Future<FinancialHealth> load(String householdId) async {
    loads++;
    return health;
  }
}
