import 'dart:convert';
import 'dart:typed_data';

import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/features/accounts/domain/account.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:financepilot/features/imports/presentation/controllers/import_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_account_repository.dart';
import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_household_repository.dart';
import '../../helpers/fake_import_repository.dart';
import '../../helpers/pump_app.dart';

void main() {
  testWidgets('imports a bank CSV after previewing it', (tester) async {
    final imports = FakeImportRepository();
    const csvText =
        'Fecha,Descripción,Cargo,Abono\n'
        '02/01/2026,OXXO,85.50,\n'
        '15/01/2026,NOMINA,,15000\n'
        'TOTAL,,85.50,15000\n';
    await pumpApp(
      tester,
      FakeAuthRepository(const Authenticated(FakeAuthRepository.user)),
      households: FakeHouseholdRepository(
        households: [FakeHouseholdRepository.home],
      ),
      accounts: FakeAccountRepository([
        FakeAccountRepository.build(
          id: 'a1',
          name: 'Nómina',
          type: AccountType.debit,
          balance: 0,
        ),
      ]),
      location: Routes.import,
      size: const Size(800, 2400),
      extraOverrides: [
        importRepositoryProvider.overrideWithValue(imports),
        statementPickerProvider.overrideWithValue(
          () async => (
            name: 'enero.csv',
            bytes: Uint8List.fromList(utf8.encode(csvText)),
          ),
        ),
      ],
    );

    await tester.tap(find.text('Elegir archivo'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('preview-counts'))).data,
      '2 movimientos listos · 1 filas ignoradas',
    );
    expect(find.text('OXXO'), findsOneWidget);
    expect(find.text(r'-$85.50'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('import-confirm')));
    await tester.tap(find.byKey(const Key('import-confirm')));
    await tester.pumpAndSettle();

    expect(imports.imported.single.map((r) => r.amount), [-85.5, 15000.0]);
    expect(
      tester.widget<Text>(find.byKey(const Key('import-result'))).data,
      '1 nuevos · 1 duplicados omitidos · 0 inválidos',
    );
    expect(find.text('enero.csv'), findsWidgets);
  });

  testWidgets('rejects unsupported files', (tester) async {
    await pumpApp(
      tester,
      FakeAuthRepository(const Authenticated(FakeAuthRepository.user)),
      households: FakeHouseholdRepository(
        households: [FakeHouseholdRepository.home],
      ),
      accounts: FakeAccountRepository([
        FakeAccountRepository.build(
          id: 'a1',
          name: 'Nómina',
          type: AccountType.debit,
          balance: 0,
        ),
      ]),
      location: Routes.import,
      extraOverrides: [
        importRepositoryProvider.overrideWithValue(FakeImportRepository()),
        statementPickerProvider.overrideWithValue(
          () async => (name: 'estado.pdf', bytes: Uint8List(0)),
        ),
      ],
    );
    await tester.tap(find.text('Elegir archivo'));
    await tester.pumpAndSettle();
    expect(find.text('Formato no soportado. Usa CSV o XLSX.'), findsOneWidget);
  });
}
