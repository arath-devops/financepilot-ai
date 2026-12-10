import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:financepilot/features/imports/domain/statement_parser.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List bytes(String s) => Uint8List.fromList(utf8.encode(s));

void main() {
  test('detects file types', () {
    expect(fileTypeFor('Movimientos.CSV'), StatementFileType.csv);
    expect(fileTypeFor('enero.xlsx'), StatementFileType.xlsx);
    expect(fileTypeFor('estado.pdf'), StatementFileType.pdf);
    expect(fileTypeFor('foto.JPEG'), StatementFileType.image);
    expect(fileTypeFor('foto.heic'), StatementFileType.image);
    expect(fileTypeFor('foto.gif'), isNull);
    expect(StatementFileType.pdf.needsOcr, isTrue);
    expect(StatementFileType.csv.needsOcr, isFalse);
    expect(
      () => readTable(Uint8List(0), StatementFileType.pdf),
      throwsA(isA<StatementFormatException>()),
    );
  });

  test('statements without a year take the latest past date', () {
    final today = DateTime(2026, 1, 10);
    expect(parseStatementDate('02/ENE', today: today), DateTime(2026, 1, 2));
    expect(parseStatementDate('28/DIC', today: today), DateTime(2025, 12, 28));
    expect(parseStatementDate('15/12', today: today), DateTime(2025, 12, 15));
    expect(
      parseStatementDate('15/12', fallbackYear: 2024),
      DateTime(2024, 12, 15),
    );
    expect(parseStatementDate('10.05', today: today), isNull);
    expect(parseStatementAmount('10.05'), 10.05);
  });

  test('parses dates in Mexican bank formats', () {
    expect(parseStatementDate('2026-01-31'), DateTime(2026, 1, 31));
    expect(parseStatementDate('31/01/2026'), DateTime(2026, 1, 31));
    expect(parseStatementDate('05-02-26'), DateTime(2026, 2, 5));
    expect(
      parseStatementDate('05/02/2026', dayFirst: false),
      DateTime(2026, 5, 2),
    );
    expect(parseStatementDate('15/ENE/2026'), DateTime(2026, 1, 15));
    expect(parseStatementDate('03 dic 2025'), DateTime(2025, 12, 3));
    expect(parseStatementDate('31/02/2026'), isNull);
    expect(parseStatementDate('OXXO'), isNull);
  });

  test('parses amounts with symbols, parentheses and trailing minus', () {
    expect(parseStatementAmount(r'$1,234.50'), 1234.5);
    expect(parseStatementAmount('(85.00)'), -85);
    expect(parseStatementAmount('200.00-'), -200);
    expect(parseStatementAmount('-1.234,56'), -1234.56);
    expect(parseStatementAmount('MXN 99'), 99);
    expect(parseStatementAmount('OXXO 1234'), isNull);
    expect(parseStatementAmount(''), isNull);
  });

  test('bank CSV with header lines, debit and credit columns', () {
    const file = '''
Cuenta: 0123456789
Periodo: Enero 2026

Fecha,Descripción,Cargo,Abono,Saldo
02/01/2026,"OXXO SUC 1234",85.50,,914.50
02/01/2026,"OXXO SUC 1234",85.50,,829.00
15/01/2026,NOMINA EMPRESA SA,,"15,000.00","15,829.00"
TOTAL,,171.00,"15,000.00",
''';
    final table = readTable(bytes(file), StatementFileType.csv);
    final mapping = detectMapping(table);
    expect(mapping.headerRow, 2);
    expect(
      (mapping.date, mapping.description, mapping.debit, mapping.credit),
      (0, 1, 2, 3),
    );
    expect(mapping.amount, isNull);

    final result = applyMapping(table, mapping);
    expect(result.skipped, 1);
    expect(
      [for (final r in result.rows) (r.amount, r.seq)],
      [(-85.5, 0), (-85.5, 1), (15000.0, 0)],
    );
    expect(result.rows.first.toJson(), {
      'posted_at': '2026-01-02',
      'description': 'OXXO SUC 1234',
      'amount': -85.5,
      'seq': 0,
    });
  });

  test('semicolon CSV in Latin-1 with a signed amount column', () {
    final file = latin1.encode(
      'Fecha;Concepto;Importe\n03/02/2026;Café Ñandú;-45,50\n04/02/2026;Depósito;1.000,00\n',
    );
    final table = readTable(Uint8List.fromList(file), StatementFileType.csv);
    final mapping = detectMapping(table);
    expect(mapping.amount, 2);
    final rows = applyMapping(table, mapping).rows;
    expect(rows.first.description, 'Café Ñandú');
    expect(rows.map((r) => r.amount), [-45.5, 1000.0]);
  });

  test('credit card exports with positive charges can be flipped', () {
    final table = readTable(
      bytes(
        'Fecha,Descripcion,Importe\n2026-03-01,AMAZON,499.00\n2026-03-05,PAGO,-2000\n',
      ),
      StatementFileType.csv,
    );
    final rows = applyMapping(
      table,
      detectMapping(table),
      chargesArePositive: true,
    ).rows;
    expect(rows.map((r) => r.amount), [-499.0, 2000.0]);
  });

  test('files without a header are guessed by content', () {
    final table = readTable(
      bytes('01/04/2026,UBER TRIP,-120.00\n02/04/2026,SPOTIFY,-129.00\n'),
      StatementFileType.csv,
    );
    final mapping = detectMapping(table);
    expect(
      (mapping.headerRow, mapping.date, mapping.description, mapping.amount),
      (-1, 0, 1, 2),
    );
    expect(applyMapping(table, mapping).rows, hasLength(2));
  });

  test('reads xlsx with real date cells', () {
    final book = Excel.createExcel();
    final sheet = book[book.getDefaultSheet()!]
      ..appendRow([
        TextCellValue('Fecha'),
        TextCellValue('Descripción'),
        TextCellValue('Monto'),
      ])
      ..appendRow([
        const DateCellValue(year: 2026, month: 6, day: 9),
        TextCellValue('Liverpool'),
        const DoubleCellValue(-1500.25),
      ]);
    expect(sheet.maxRows, 2);
    final table = readTable(
      Uint8List.fromList(book.encode()!),
      StatementFileType.xlsx,
    );
    expect(table[1].first, '2026-06-09');
    final rows = applyMapping(table, detectMapping(table)).rows;
    expect(rows.single.amount, -1500.25);
    expect(rows.single.postedAt, DateTime(2026, 6, 9));
  });

  test('garbage xlsx raises a format error', () {
    expect(
      () => readTable(bytes('not a zip'), StatementFileType.xlsx),
      throwsA(isA<StatementFormatException>()),
    );
  });
}
