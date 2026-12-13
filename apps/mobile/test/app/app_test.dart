import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_auth_repository.dart';
import '../helpers/pump_app.dart';

void main() {
  testWidgets('signed-out user lands on login', (tester) async {
    await pumpApp(tester, FakeAuthRepository());
    expect(find.text('Tus finanzas, con copiloto.'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('signed-in phone layout shows bottom navigation', (tester) async {
    await pumpApp(
      tester,
      FakeAuthRepository(const Authenticated(FakeAuthRepository.user)),
    );
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Aquí verás tu resumen financiero.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('shell-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Presupuestos'), findsOneWidget);
    await tester.tap(find.text('Presupuestos'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Presupuestos'), findsOneWidget);

    await tester.tap(find.text('Inicio'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Copiloto'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Copiloto'), findsOneWidget);
  });

  testWidgets('signed-in wide layout shows the sidebar', (tester) async {
    await pumpApp(
      tester,
      FakeAuthRepository(const Authenticated(FakeAuthRepository.user)),
      size: const Size(1280, 800),
    );
    expect(find.byKey(const Key('app-sidebar')), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('session expiry sends the user back to login', (tester) async {
    final auth = FakeAuthRepository(
      const Authenticated(FakeAuthRepository.user),
    );
    await pumpApp(tester, auth);
    auth.emit(const Unauthenticated());
    await tester.pumpAndSettle();
    expect(find.text('Tus finanzas, con copiloto.'), findsOneWidget);
  });

  testWidgets('sign out from More returns to login', (tester) async {
    final auth = FakeAuthRepository(
      const Authenticated(FakeAuthRepository.user),
    );
    await pumpApp(tester, auth, size: const Size(400, 1300));
    await tester.tap(find.text('Más'));
    await tester.pumpAndSettle();
    expect(find.text('ana@test.mx'), findsOneWidget);
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(auth.calls, contains('signOut'));
    expect(find.text('Tus finanzas, con copiloto.'), findsOneWidget);
  });
}
