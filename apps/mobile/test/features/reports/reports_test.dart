import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:financepilot/features/dashboard/domain/dashboard.dart';
import 'package:financepilot/features/reports/domain/report.dart';
import 'package:financepilot/features/reports/presentation/controllers/report_providers.dart';
import 'package:financepilot/features/transactions/domain/transaction.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_dashboard_repository.dart';
import '../../helpers/fake_household_repository.dart';
import '../../helpers/fake_transaction_repository.dart';
import '../../helpers/pump_app.dart';

final List<Transaction> _moves = [
  FakeTransactionRepository.build(
    id: 't1',
    description: 'OXXO Centro ñ 🍕',
    signed: -120.5,
    postedAt: DateTime(2026, 11, 3),
  ),
  FakeTransactionRepository.build(
    id: 't2',
    description: '=HYPERLINK("x")',
    signed: 20000,
    postedAt: DateTime(2026, 11, 2),
  ),
];

ReportData _data() => ReportData(
  householdName: 'Casa',
  month: DateTime(2026, 11),
  dashboard: DashboardData.fromJson(FakeDashboardRepository.sample()),
  transactions: _moves,
);

void main() {
  final l = lookupAppLocalizations(const Locale('es'));
  setUpAll(() => initializeDateFormatting('es-MX'));

  test('CSV has the movements, a BOM and no live formulas', () async {
    final bytes = await buildReport(ReportFormat.csv, _data(), l, 'es-MX');
    final text = utf8.decode(bytes);
    expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);
    expect(text, startsWith('Fecha,Descripción,Categoría,Cuenta'));
    expect(
      text,
      contains('2026-11-03,OXXO Centro ñ 🍕,Sin categoría,Nómina,-120.5,MXN'),
    );
    expect(text, contains(''''=HYPERLINK'''));
  });

  test('Excel has a summary and a movements sheet', () async {
    final bytes = await buildReport(ReportFormat.xlsx, _data(), l, 'es-MX');
    final book = Excel.decodeBytes(bytes);
    expect(book.tables.keys, unorderedEquals(['Resumen', 'Movimientos']));
    final income = book.tables['Resumen']!.rows.firstWhere(
      (r) => '${r.first?.value}' == 'Ingresos',
    );
    expect('${income[1]?.value}', '20000');
    final moves = book.tables['Movimientos']!.rows;
    expect(moves, hasLength(3));
    expect(moves[1][4]?.value, const DoubleCellValue(-120.5));
  });

  test('PDF builds even with characters Helvetica cannot draw', () async {
    final bytes = await buildReport(ReportFormat.pdf, _data(), l, 'es-MX');
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
  });

  testWidgets('downloads the chosen month from Más → Reportes', (tester) async {
    final saved = <(String, Uint8List, String)>[];
    final dashboard = FakeDashboardRepository();
    await pumpApp(
      tester,
      FakeAuthRepository(const Authenticated(FakeAuthRepository.user)),
      households: FakeHouseholdRepository(
        households: [FakeHouseholdRepository.home],
      ),
      transactions: FakeTransactionRepository(_moves),
      dashboard: dashboard,
      location: '/more/reports',
      extraOverrides: [
        reportSaverProvider.overrideWithValue(
          (name, bytes, mime) async => saved.add((name, bytes, mime)),
        ),
      ],
    );

    await tester.tap(find.byKey(const Key('report-month')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('octubre de 2026').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('report-csv')));
    await tester.pumpAndSettle();

    expect(dashboard.calls, ['2026-10-01..2026-10-31 all base']);
    expect(saved.single.$1, 'reporte-2026-10.csv');
    expect(saved.single.$3, 'text/csv');
  });
}
