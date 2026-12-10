import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:financepilot/features/goals/presentation/controllers/goal_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_goal_repository.dart';
import '../../helpers/fake_household_repository.dart';
import '../../helpers/pump_app.dart';

Future<void> _pump(WidgetTester tester, FakeGoalRepository goals) => pumpApp(
  tester,
  FakeAuthRepository(const Authenticated(FakeAuthRepository.user)),
  households: FakeHouseholdRepository(
    households: [FakeHouseholdRepository.home],
  ),
  location: '/more/goals',
  extraOverrides: [goalRepositoryProvider.overrideWithValue(goals)],
);

void main() {
  testWidgets('shows progress and adds a contribution', (tester) async {
    final goals = FakeGoalRepository([
      FakeGoalRepository.build(estimatedDate: DateTime(2027, 7)),
    ]);
    await _pump(tester, goals);

    expect(find.text('30 %'), findsOneWidget);
    expect(find.text(r'$3,000.00 de $10,000.00'), findsOneWidget);
    expect(find.textContaining('A este ritmo llegas'), findsOneWidget);

    await tester.tap(find.text('Fondo de emergencia'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('goal-contribution')), '2000');
    await tester.tap(find.byKey(const Key('goal-contribution-save')));
    await tester.pumpAndSettle();

    expect(goals.contributions, ['g1:2000.0']);
    expect(find.text('50 %'), findsOneWidget);
  });

  testWidgets('creates a goal', (tester) async {
    final goals = FakeGoalRepository();
    await _pump(tester, goals);
    expect(find.textContaining('Aún no tienes metas'), findsOneWidget);

    await tester.tap(find.byKey(const Key('goal-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('goal-name')), 'Vacaciones');
    await tester.enterText(find.byKey(const Key('goal-target')), '25000');
    await tester.tap(find.byKey(const Key('goal-save')));
    await tester.pumpAndSettle();

    expect(goals.created.single.targetAmount, 25000);
    expect(find.text('Vacaciones'), findsOneWidget);
  });
}
