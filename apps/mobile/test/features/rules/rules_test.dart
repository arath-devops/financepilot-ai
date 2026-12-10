import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:financepilot/features/rules/domain/rule.dart';
import 'package:financepilot/features/rules/presentation/controllers/rule_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_household_repository.dart';
import '../../helpers/fake_rule_repository.dart';
import '../../helpers/pump_app.dart';

Future<void> _pump(WidgetTester tester, FakeRuleRepository rules) => pumpApp(
  tester,
  FakeAuthRepository(const Authenticated(FakeAuthRepository.user)),
  households: FakeHouseholdRepository(
    households: [FakeHouseholdRepository.home],
  ),
  location: '/more/rules',
  extraOverrides: [ruleRepositoryProvider.overrideWithValue(rules)],
);

void main() {
  testWidgets('lists rules, toggles one and saves a percentage as a ratio', (
    tester,
  ) async {
    final rules = FakeRuleRepository(
      rules: [
        const FinancialRule(
          id: 'r1',
          name: 'Categoría que sube',
          metric: 'category_spend_change',
          operator: '>=',
          threshold: 0.3,
          action: 'recommendation',
          templateKey: 'category_spike',
        ),
      ],
    );
    await _pump(tester, rules);

    expect(find.text('Categoría que sube'), findsOneWidget);
    expect(find.textContaining('>= 30 % → Recomendación'), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(rules.calls, ['enabled:r1:false']);

    await tester.tap(find.byKey(const Key('rule-edit-r1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('rule-threshold')), '45');
    await tester.tap(find.byKey(const Key('rule-save')));
    await tester.pumpAndSettle();
    expect(rules.calls.last, 'save:r1');
    expect(rules.saved!.threshold, closeTo(0.45, 1e-9));
    expect(rules.saved!.metric, 'category_spend_change');
  });

  testWidgets('a new rule needs a name', (tester) async {
    final rules = FakeRuleRepository();
    await _pump(tester, rules);
    await tester.tap(find.byKey(const Key('rule-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rule-save')));
    await tester.pumpAndSettle();
    expect(find.text('Ponle un nombre'), findsOneWidget);
    expect(rules.calls, isEmpty);

    await tester.enterText(find.byKey(const Key('rule-name')), 'Mi regla');
    await tester.tap(find.byKey(const Key('rule-save')));
    await tester.pumpAndSettle();
    expect(rules.calls, ['save:new']);
    expect(rules.saved!.threshold, isNull);
  });

  testWidgets('shows recommendations and marks them read', (tester) async {
    final rules = FakeRuleRepository(
      insights: [
        Insight(
          id: 'i1',
          kind: 'recommendation',
          title: 'Tu gasto en Restaurantes subió 35 %',
          body: 'Revisa si puedes recortar un poco este mes.',
          createdAt: DateTime(2026, 11, 28, 10),
        ),
      ],
    );
    await _pump(tester, rules);
    await tester.tap(find.byKey(const Key('insights-tab')));
    await tester.pumpAndSettle();
    expect(find.text('Tu gasto en Restaurantes subió 35 %'), findsOneWidget);

    await tester.tap(find.byKey(const Key('insights-read-all')));
    await tester.pumpAndSettle();
    expect(rules.calls, ['read:all']);
  });
}
