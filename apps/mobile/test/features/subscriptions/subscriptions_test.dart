import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:financepilot/features/subscriptions/presentation/controllers/subscription_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_household_repository.dart';
import '../../helpers/fake_subscription_repository.dart';
import '../../helpers/pump_app.dart';

Future<void> _pump(WidgetTester tester, FakeSubscriptionRepository subs) =>
    pumpApp(
      tester,
      FakeAuthRepository(const Authenticated(FakeAuthRepository.user)),
      households: FakeHouseholdRepository(
        households: [FakeHouseholdRepository.home],
      ),
      location: '/more/subscriptions',
      extraOverrides: [subscriptionRepositoryProvider.overrideWithValue(subs)],
    );

void main() {
  testWidgets('lists subscriptions with their yearly total and ignores one', (
    tester,
  ) async {
    final subs = FakeSubscriptionRepository([
      FakeSubscriptionRepository.build(),
      FakeSubscriptionRepository.build(id: 's2', name: 'Spotify', amount: 129),
    ]);
    await _pump(tester, subs);

    expect(find.text('Netflix'), findsOneWidget);
    expect(find.textContaining(r'$249.00 · Mensual'), findsOneWidget);
    expect(find.textContaining('Próximo cargo'), findsNWidgets(2));
    expect(find.text(r'$4,536.00'), findsOneWidget);

    await tester.tap(find.byKey(const Key('subscription-menu-s2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No es suscripción').last);
    await tester.pumpAndSettle();

    expect(subs.calls, ['s2:ignored']);
    expect(find.text(r'$2,988.00'), findsOneWidget);
    expect(find.textContaining('No es suscripción'), findsOneWidget);
  });

  testWidgets('explains when nothing was found yet', (tester) async {
    await _pump(tester, FakeSubscriptionRepository());
    expect(find.textContaining('Aún no encontramos'), findsOneWidget);
  });
}
