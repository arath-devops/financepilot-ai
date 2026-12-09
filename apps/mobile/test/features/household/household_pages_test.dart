import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:financepilot/features/household/domain/household.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_household_repository.dart';
import '../../helpers/pump_app.dart';

FakeAuthRepository signedIn() =>
    FakeAuthRepository(const Authenticated(FakeAuthRepository.user));

FakeHouseholdRepository withHome({HouseholdRole role = HouseholdRole.owner}) =>
    FakeHouseholdRepository(
      households: [
        Household(
          id: 'h1',
          name: 'Casa Ana',
          baseCurrency: Currency.mxn,
          ownerId: 'u1',
          myRole: role,
        ),
      ],
      members: const [
        FakeHouseholdRepository.ana,
        FakeHouseholdRepository.beto,
      ],
    );

void main() {
  testWidgets('More opens the household with its members', (tester) async {
    await pumpApp(tester, signedIn(), households: withHome());
    await tester.tap(find.text('Más'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mi hogar'));
    await tester.pumpAndSettle();

    expect(find.text('Casa Ana'), findsOneWidget);
    expect(find.text('Moneda base: Peso mexicano (MXN)'), findsOneWidget);
    expect(find.text('Ana López (Tú)'), findsOneWidget);
    expect(find.text('Beto Ruiz'), findsOneWidget);
    expect(find.text('Miembro · Cónyuge'), findsOneWidget);
  });

  testWidgets('owner invites a member and gets a copyable link', (
    tester,
  ) async {
    final households = withHome();
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await pumpApp(
      tester,
      signedIn(),
      households: households,
      location: Routes.household,
    );
    await tester.tap(find.text('Invitar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'carla@test.mx');
    await tester.tap(find.widgetWithText(FilledButton, 'Invitar'));
    await tester.pumpAndSettle();

    expect(households.calls, contains('invite:carla@test.mx:member:spouse'));
    final link = tester.widget<SelectableText>(
      find.byKey(const Key('invite-link')),
    );
    expect(link.data, endsWith('/invite?token=tok123'));

    await tester.tap(find.text('Copiar'));
    await tester.pumpAndSettle();
    expect(clipboard, link.data);

    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(find.text('carla@test.mx'), findsOneWidget);
  });

  testWidgets('invite dialog validates the email', (tester) async {
    final households = withHome();
    await pumpApp(
      tester,
      signedIn(),
      households: households,
      location: Routes.household,
    );
    await tester.tap(find.text('Invitar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'no-es-correo');
    await tester.tap(find.widgetWithText(FilledButton, 'Invitar'));
    await tester.pumpAndSettle();
    expect(find.text('Correo no válido'), findsOneWidget);
    expect(households.calls, isEmpty);
  });

  testWidgets('plain members cannot invite or manage others', (tester) async {
    await pumpApp(
      tester,
      signedIn(),
      households: withHome(role: HouseholdRole.member),
      location: Routes.household,
    );
    expect(find.text('Invitar'), findsNothing);
    expect(find.byTooltip('Editar hogar'), findsNothing);
    expect(find.text('Invitaciones pendientes'), findsNothing);
  });

  testWidgets('owner removes a member after confirming', (tester) async {
    final households = withHome();
    await pumpApp(
      tester,
      signedIn(),
      households: households,
      location: Routes.household,
    );
    await tester.tap(find.byWidgetPredicate((w) => w is PopupMenuButton).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitar del hogar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Quitar del hogar'));
    await tester.pumpAndSettle();

    expect(households.calls, ['remove:u2']);
    expect(find.text('Beto Ruiz'), findsNothing);
  });

  testWidgets('owner changes the base currency', (tester) async {
    final households = withHome();
    await pumpApp(
      tester,
      signedIn(),
      households: households,
      location: Routes.household,
    );
    await tester.tap(find.byTooltip('Editar hogar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Peso mexicano (MXN)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dólar estadounidense (USD)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(households.calls, ['update:h1:null:USD']);
    expect(
      find.text('Moneda base: Dólar estadounidense (USD)'),
      findsOneWidget,
    );
  });

  testWidgets('invitation link asks signed-out users to log in first', (
    tester,
  ) async {
    await pumpApp(tester, FakeAuthRepository(), location: '/invite?token=abc');
    expect(find.text('Tus finanzas, con copiloto.'), findsOneWidget);
  });

  testWidgets('accepting an invitation switches to the new household', (
    tester,
  ) async {
    final households = withHome();
    await pumpApp(
      tester,
      signedIn(),
      households: households,
      location: '/invite?token=abc',
    );
    expect(find.text('abc'), findsOneWidget);
    await tester.tap(find.text('Unirme'));
    await tester.pumpAndSettle();

    expect(households.calls, ['accept:abc', 'default:h2']);
    expect(find.text('Casa Beto'), findsOneWidget);
  });

  testWidgets('an invalid invitation shows why', (tester) async {
    final households = withHome()
      ..nextFailure = const HouseholdFailure(
        HouseholdFailureKind.invalidInvitation,
      );
    await pumpApp(
      tester,
      signedIn(),
      households: households,
      location: '/invite?token=old',
    );
    await tester.tap(find.text('Unirme'));
    await tester.pumpAndSettle();
    expect(
      find.text('La invitación no es válida o ya venció.'),
      findsOneWidget,
    );
  });
}
