import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:financepilot/features/copilot/domain/copilot.dart';
import 'package:financepilot/features/copilot/presentation/controllers/copilot_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_copilot_repository.dart';
import '../../helpers/fake_household_repository.dart';
import '../../helpers/pump_app.dart';

Future<void> _pump(WidgetTester tester, FakeCopilotRepository copilot) =>
    pumpApp(
      tester,
      FakeAuthRepository(const Authenticated(FakeAuthRepository.user)),
      households: FakeHouseholdRepository(
        households: [FakeHouseholdRepository.home],
      ),
      location: '/copilot',
      extraOverrides: [copilotRepositoryProvider.overrideWithValue(copilot)],
    );

void main() {
  testWidgets('answers a suggestion and keeps the conversation going', (
    tester,
  ) async {
    final copilot = FakeCopilotRepository();
    await _pump(tester, copilot);

    expect(find.text('Pregúntale a tus finanzas'), findsOneWidget);
    await tester.tap(find.text('¿En qué gasté más este mes?'));
    await tester.pumpAndSettle();
    expect(
      find.text('Respuesta a: ¿En qué gasté más este mes?'),
      findsOneWidget,
    );

    await tester.enterText(find.byKey(const Key('copilot-input')), '¿Y Uber?');
    await tester.tap(find.byKey(const Key('copilot-send')));
    await tester.pumpAndSettle();

    expect(find.text('Respuesta a: ¿Y Uber?'), findsOneWidget);
    expect(copilot.calls, [
      '-:¿En qué gasté más este mes?',
      'c1:¿Y Uber?',
    ]);

    await tester.tap(find.byTooltip('Nueva conversación'));
    await tester.pumpAndSettle();
    expect(find.text('Pregúntale a tus finanzas'), findsOneWidget);
  });

  testWidgets('gives the question back when the AI is not set up', (
    tester,
  ) async {
    final copilot = FakeCopilotRepository()
      ..failure = const CopilotFailure('503', aiUnavailable: true);
    await _pump(tester, copilot);

    await tester.enterText(find.byKey(const Key('copilot-input')), 'Hola');
    await tester.tap(find.byKey(const Key('copilot-send')));
    await tester.pumpAndSettle();

    expect(find.textContaining('aún no está configurado'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Hola'), findsOneWidget);
  });
}
