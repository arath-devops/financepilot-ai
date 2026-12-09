import 'package:financepilot/features/auth/domain/auth_failure.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/pump_app.dart';

Finder field(String label) => find.widgetWithText(TextFormField, label);

void main() {
  testWidgets('login validates before calling the backend', (tester) async {
    final auth = FakeAuthRepository();
    await pumpApp(tester, auth);
    await tester.tap(find.widgetWithText(FilledButton, 'Iniciar sesión'));
    await tester.pumpAndSettle();
    expect(find.text('Campo obligatorio'), findsNWidgets(2));
    expect(auth.calls, isEmpty);
  });

  testWidgets('successful login opens the dashboard', (tester) async {
    final auth = FakeAuthRepository();
    await pumpApp(tester, auth);
    await tester.enterText(field('Correo electrónico'), 'ana@test.mx');
    await tester.enterText(field('Contraseña'), 'Finanzas2026');
    await tester.tap(find.text('Recordarme'));
    await tester.tap(find.widgetWithText(FilledButton, 'Iniciar sesión'));
    await tester.pumpAndSettle();
    expect(auth.calls, ['signIn:ana@test.mx:false']);
    expect(find.text('Aquí verás tu resumen financiero.'), findsOneWidget);
  });

  testWidgets('wrong credentials show a friendly error', (tester) async {
    final auth = FakeAuthRepository()
      ..nextFailure = const AuthFailure(AuthFailureKind.invalidCredentials);
    await pumpApp(tester, auth);
    await tester.enterText(field('Correo electrónico'), 'ana@test.mx');
    await tester.enterText(field('Contraseña'), 'mala');
    await tester.tap(find.widgetWithText(FilledButton, 'Iniciar sesión'));
    await tester.pumpAndSettle();
    expect(find.text('Correo o contraseña incorrectos.'), findsOneWidget);
  });

  testWidgets('social buttons start OAuth', (tester) async {
    final auth = FakeAuthRepository();
    await pumpApp(tester, auth);
    await tester.ensureVisible(find.text('Continuar con Microsoft'));
    await tester.tap(find.text('Continuar con Microsoft'));
    await tester.pumpAndSettle();
    expect(auth.calls, ['oauth:microsoft']);
  });

  testWidgets('registration requires consent and leads to email verification', (
    tester,
  ) async {
    final auth = FakeAuthRepository();
    await pumpApp(tester, auth);
    await tester.ensureVisible(find.text('Crear cuenta'));
    await tester.tap(find.text('Crear cuenta'));
    await tester.pumpAndSettle();

    await tester.enterText(field('Nombre(s)'), 'Ana');
    await tester.enterText(field('Apellido paterno'), 'García');
    await tester.enterText(field('Correo electrónico'), 'ana@test.mx');
    await tester.enterText(field('Contraseña'), 'Finanzas2026');
    await tester.enterText(field('Confirma tu contraseña'), 'Finanzas2026');
    final submit = find.widgetWithText(FilledButton, 'Crear cuenta');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Debes aceptar para continuar'), findsOneWidget);
    expect(auth.calls, isEmpty);

    await tester.tap(find.text('Acepto los Términos y el Aviso de privacidad'));
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(auth.calls, ['signUp:ana@test.mx:Ana:García']);
    expect(find.text('Confirma tu correo'), findsOneWidget);
    expect(find.textContaining('ana@test.mx'), findsOneWidget);
  });

  testWidgets(
    'forgot password confirms without revealing if the account exists',
    (tester) async {
      final auth = FakeAuthRepository();
      await pumpApp(tester, auth);
      await tester.tap(find.text('¿Olvidaste tu contraseña?'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Correo electrónico'), 'ana@test.mx');
      await tester.tap(find.widgetWithText(FilledButton, 'Enviar enlace'));
      await tester.pumpAndSettle();
      expect(auth.calls, ['reset:ana@test.mx']);
      expect(
        find.textContaining('Si existe una cuenta con ana@test.mx'),
        findsOneWidget,
      );
    },
  );
}
