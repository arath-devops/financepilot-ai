import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:financepilot/features/forecast/domain/financial_health.dart';
import 'package:financepilot/features/forecast/presentation/controllers/financial_health_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_financial_health_repository.dart';
import '../../helpers/fake_household_repository.dart';
import '../../helpers/pump_app.dart';

Future<void> _pump(WidgetTester tester, FakeFinancialHealthRepository repo) =>
    pumpApp(
      tester,
      FakeAuthRepository(const Authenticated(FakeAuthRepository.user)),
      households: FakeHouseholdRepository(
        households: [FakeHouseholdRepository.home],
      ),
      size: const Size(400, 1600),
      location: '/more/forecast',
      extraOverrides: [
        financialHealthRepositoryProvider.overrideWithValue(repo),
      ],
    );

Forecast _forecast(
  int days,
  String scenario,
  double end, {
  DateTime? negativeOn,
  int history = 6,
}) => Forecast(
  horizonDays: days,
  scenario: scenario,
  points: [(DateTime(2026, 12, 10), 10000), (DateTime(2027, 3, 10), end)],
  historyMonths: history,
  monthlyIncome: 20000,
  monthlyExpense: 15000,
  negativeOn: negativeOn,
);

FinancialScore _score(int score, DateTime on) => FinancialScore(
  score: score,
  on: on,
  components: const [
    ScoreComponent(key: 'savings_rate', weight: 20, points: 20),
    ScoreComponent(key: 'emergency_fund', weight: 15, points: 7.5),
    ScoreComponent(key: 'budget_adherence', weight: 15),
  ],
);

void main() {
  testWidgets('shows the score with its components and the forecast', (
    tester,
  ) async {
    await _pump(
      tester,
      FakeFinancialHealthRepository(
        FinancialHealth(
          scores: [
            _score(88, DateTime(2026, 12, 10)),
            _score(95, DateTime(2026, 12, 9)),
          ],
          forecasts: [
            _forecast(90, 'probable', 25000),
            _forecast(90, 'conservative', 12000),
            _forecast(90, 'optimistic', 31000),
            _forecast(
              365,
              'probable',
              -3000,
              negativeOn: DateTime(2027, 11, 2),
            ),
          ],
        ),
      ),
    );

    expect(find.text('88'), findsOneWidget);
    expect(find.text('Bajó 7 pts'), findsOneWidget);
    expect(find.text('7.5 de 15 pts'), findsOneWidget);
    expect(find.textContaining('6 meses de gastos'), findsOneWidget);
    expect(find.text('Sin datos'), findsOneWidget);
    expect(find.text(r'$25,000.00'), findsOneWidget);
    expect(find.textContaining('llegaría a cero'), findsNothing);

    await tester.tap(find.text('12 meses'));
    await tester.pumpAndSettle();
    expect(find.text(r'-$3,000.00'), findsOneWidget);
    expect(find.textContaining('llegaría a cero'), findsOneWidget);
  });

  testWidgets('explains when there is no data yet', (tester) async {
    await _pump(tester, FakeFinancialHealthRepository());
    expect(find.textContaining('Aún no hay datos'), findsOneWidget);
  });
}
