import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:financepilot/core/money/money_format.dart';

/// Pure parsing of bank exports (CSV / XLSX) into rows ready to import.
/// No I/O, so every bank format we meet can be pinned down with a unit test.

enum StatementFileType {
  csv,
  xlsx,
  pdf,
  image;

  /// PDFs and photos go through OCR on the server instead of [readTable].
  bool get needsOcr => this == pdf || this == image;
}

StatementFileType? fileTypeFor(String fileName) {
  final ext = fileName.split('.').last.toLowerCase();
  return switch (ext) {
    'csv' || 'txt' => StatementFileType.csv,
    'xlsx' => StatementFileType.xlsx,
    'pdf' => StatementFileType.pdf,
    'png' || 'jpg' || 'jpeg' || 'heic' => StatementFileType.image,
    _ => null,
  };
}

class StatementFormatException implements Exception {
  const new(this.message);

  final String message;

  @override
  String toString() => 'StatementFormatException($message)';
}

/// Reads the file into a grid of trimmed strings. Excel dates become `yyyy-mm-dd`.
List<List<String>> readTable(Uint8List bytes, StatementFileType type) =>
    switch (type) {
      StatementFileType.csv => _readCsv(bytes),
      StatementFileType.xlsx => _readXlsx(bytes),
      StatementFileType.pdf || StatementFileType.image =>
        throw const StatementFormatException('needs OCR'),
    };

List<List<String>> _readCsv(Uint8List bytes) {
  String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    // Many Mexican bank exports are Windows-1252 / Latin-1.
    text = latin1.decode(bytes);
  }
  if (text.startsWith('﻿')) text = text.substring(1);
  final rows = csv.decode(text);
  return [
    for (final row in rows)
      if (row.any((c) => '$c'.trim().isNotEmpty))
        [for (final c in row) '$c'.trim()],
  ];
}

List<List<String>> _readXlsx(Uint8List bytes) {
  final Excel book;
  try {
    book = Excel.decodeBytes(bytes);
  } on Object {
    throw const StatementFormatException('unreadable xlsx');
  }
  final sheet = book.tables.values.where((t) => t.maxRows > 0).firstOrNull;
  if (sheet == null) return const [];
  String cell(Data? d) => switch (d?.value) {
    null => '',
    DateCellValue(:final year, :final month, :final day) ||
    DateTimeCellValue(
      :final year,
      :final month,
      :final day,
    ) => _iso(year, month, day),
    final v => '$v'.trim(),
  };
  return [
    for (final row in sheet.rows)
      if (row.any((c) => cell(c).isNotEmpty)) [for (final c in row) cell(c)],
  ];
}

String _iso(int y, int m, int d) =>
    '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}-'
    '${d.toString().padLeft(2, '0')}';

/// Which column holds what. Either [amount] or at least one of [debit]/[credit].
class ColumnMapping {
  const new({
    required this.headerRow,
    this.date,
    this.description,
    this.amount,
    this.debit,
    this.credit,
  });

  /// Index of the header row; data starts on the next row. -1 when there is none.
  final int headerRow;
  final int? date;
  final int? description;
  final int? amount;
  final int? debit;
  final int? credit;

  bool get isComplete =>
      date != null &&
      description != null &&
      (amount != null || debit != null || credit != null);

  ColumnMapping copyWith({
    int? Function()? date,
    int? Function()? description,
    int? Function()? amount,
    int? Function()? debit,
    int? Function()? credit,
  }) => ColumnMapping(
    headerRow: headerRow,
    date: date != null ? date() : this.date,
    description: description != null ? description() : this.description,
    amount: amount != null ? amount() : this.amount,
    debit: debit != null ? debit() : this.debit,
    credit: credit != null ? credit() : this.credit,
  );
}

final _dateHeader = RegExp('fecha|date|^data', caseSensitive: false);
final _descHeader = RegExp(
  'descripci|concepto|description|detalle|movimiento|referencia|establecimiento|narrative',
  caseSensitive: false,
);
final _amountHeader = RegExp(
  r'^(importe|monto|amount|valor|cantidad)\b',
  caseSensitive: false,
);
final _debitHeader = RegExp(
  'cargo|retiro|d[ée]bito|debit|withdraw|salida',
  caseSensitive: false,
);
final _creditHeader = RegExp(
  'abono|dep[óo]sito|cr[ée]dito|credit|deposit|entrada',
  caseSensitive: false,
);

/// Finds the header row and the columns by name; falls back to content.
ColumnMapping detectMapping(List<List<String>> rows) {
  for (var i = 0; i < rows.length && i < 15; i++) {
    final header = rows[i];
    int? find(RegExp re, [Set<int> skip = const {}]) {
      for (var c = 0; c < header.length; c++) {
        if (!skip.contains(c) && re.hasMatch(header[c])) return c;
      }
      return null;
    }

    final date = find(_dateHeader);
    if (date == null) continue;
    final debit = find(_debitHeader, {date});
    final credit = find(_creditHeader, {date, ?debit});
    final amount = find(_amountHeader, {date, ?debit, ?credit});
    final description = find(_descHeader, {date, ?debit, ?credit, ?amount});
    final mapping = ColumnMapping(
      headerRow: i,
      date: date,
      description: description,
      amount: amount,
      debit: debit,
      credit: credit,
    );
    if (mapping.isComplete) return mapping;
  }
  return _guessByContent(rows);
}

ColumnMapping _guessByContent(List<List<String>> rows) {
  final sample = rows.take(20).toList();
  if (sample.isEmpty) return const ColumnMapping(headerRow: -1);
  final width = sample.map((r) => r.length).reduce((a, b) => a > b ? a : b);
  double share(int c, bool Function(String) test) {
    final cells = sample.where((r) => c < r.length && r[c].isNotEmpty);
    if (cells.isEmpty) return 0;
    return cells.where((r) => test(r[c])).length / cells.length;
  }

  int? best(bool Function(String) test, Set<int> skip) {
    int? pick;
    var score = 0.5;
    for (var c = 0; c < width; c++) {
      if (skip.contains(c)) continue;
      final s = share(c, test);
      if (s > score) (pick, score) = (c, s);
    }
    return pick;
  }

  final date = best((v) => parseStatementDate(v) != null, {});
  final amount = best((v) => parseStatementAmount(v) != null, {?date});
  final description = best(
    (v) => parseStatementAmount(v) == null && parseStatementDate(v) == null,
    {?date, ?amount},
  );
  // If the first row is text in the date column, it is a header.
  final hasHeader =
      date != null && parseStatementDate(rows.first[date]) == null;
  return ColumnMapping(
    headerRow: hasHeader ? 0 : -1,
    date: date,
    description: description,
    amount: amount,
  );
}

const _months = {
  'ene': 1,
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'abr': 4,
  'apr': 4,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'ago': 8,
  'aug': 8,
  'sep': 9,
  'set': 9,
  'oct': 10,
  'out': 10,
  'nov': 11,
  'dic': 12,
  'dec': 12,
  'dez': 12,
};

/// Accepts `2026-01-31`, `31/01/2026`, `31-01-26`, `31/ene/2026`, `31 ENE 2026`,
/// and year-less `31/ENE` or `31/01` as printed in PDF statements.
/// Numeric dates are day-first (Mexico) unless [dayFirst] is false.
/// Year-less dates take [fallbackYear], or the latest year that is not in the future.
DateTime? parseStatementDate(
  String input, {
  bool dayFirst = true,
  int? fallbackYear,
  DateTime? today,
}) {
  final v = input.trim().toLowerCase();
  if (v.isEmpty) return null;
  var m = RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})').firstMatch(v);
  if (m != null) {
    return _date(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }
  m = RegExp(r'^(\d{1,2})[-/. ]([a-zç]{3})[a-z]*\.?[-/. ](\d{2,4})')
      .firstMatch(v);
  if (m != null) {
    final month = _months[m[2]];
    if (month == null) return null;
    return _date(_year(m[3]!), month, int.parse(m[1]!));
  }
  m = RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{2,4})$').firstMatch(v);
  if (m != null) {
    final a = int.parse(m[1]!);
    final b = int.parse(m[2]!);
    final (day, month) = dayFirst ? (a, b) : (b, a);
    return _date(_year(m[3]!), month, day);
  }
  // Year-less: "02/ENE", "2 ene", "02/01".
  int? month;
  int? day;
  m = RegExp(r'^(\d{1,2})[-/. ]([a-zç]{3})[a-z]*\.?$').firstMatch(v);
  if (m != null) {
    month = _months[m[2]];
    day = int.parse(m[1]!);
  } else {
    // Only "/" and "-": "10.05" is an amount, not a date.
    m = RegExp(r'^(\d{1,2})[-/](\d{1,2})$').firstMatch(v);
    if (m != null) {
      final a = int.parse(m[1]!);
      final b = int.parse(m[2]!);
      (day, month) = dayFirst ? (a, b) : (b, a);
    }
  }
  if (month == null || day == null) return null;
  final now = today ?? DateTime.now();
  var year = fallbackYear ?? now.year;
  if (fallbackYear == null && DateTime(year, month, day).isAfter(now)) year--;
  return _date(year, month, day);
}

int _year(String y) => y.length == 2 ? 2000 + int.parse(y) : int.parse(y);

DateTime? _date(int y, int m, int d) {
  if (m < 1 || m > 12 || d < 1 || d > 31 || y < 1990 || y > 2100) return null;
  final date = DateTime(y, m, d);
  return date.month == m ? date : null;
}

/// Like [parseAmount] but also understands `(1,234.00)` and trailing minus.
double? parseStatementAmount(String input) {
  var v = input.trim();
  if (v.isEmpty || !RegExp(r'\d').hasMatch(v)) return null;
  // Reject values that are clearly dates or long references.
  if (parseStatementDate(v) != null) return null;
  var negative = false;
  if (v.startsWith('(') && v.endsWith(')')) {
    negative = true;
    v = v.substring(1, v.length - 1);
  }
  if (v.endsWith('-')) {
    negative = true;
    v = v.substring(0, v.length - 1);
  }
  if (RegExp('[a-zA-Z]{2,}')
      .hasMatch(v.replaceAll(RegExp('MXN|USD|EUR'), ''))) {
    return null;
  }
  final n = parseAmount(v)?.toDouble();
  if (n == null) return null;
  return negative ? -n.abs() : n;
}

class StatementRow {
  const new({
    required this.postedAt,
    required this.description,
    required this.amount,
    this.seq = 0,
  });

  final DateTime postedAt;
  final String description;

  /// Signed from the account's point of view: charges are negative.
  final double amount;

  /// Occurrence number among identical rows of the same file.
  final int seq;

  Map<String, dynamic> toJson() => {
    'posted_at': _iso(postedAt.year, postedAt.month, postedAt.day),
    'description': description,
    'amount': amount,
    'seq': seq,
  };
}

class ParseResult {
  const new({required this.rows, required this.skipped});

  final List<StatementRow> rows;

  /// Data rows that had no valid date, description or amount.
  final int skipped;
}

/// Turns the grid into rows using [mapping].
/// [chargesArePositive]: credit card exports often list purchases as positive.
ParseResult applyMapping(
  List<List<String>> table,
  ColumnMapping mapping, {
  bool dayFirst = true,
  bool chargesArePositive = false,
}) {
  if (!mapping.isComplete) return const ParseResult(rows: [], skipped: 0);
  String at(List<String> row, int? c) =>
      c != null && c < row.length ? row[c] : '';

  final rows = <StatementRow>[];
  var skipped = 0;
  final seen = <String, int>{};
  for (final row in table.skip(mapping.headerRow + 1)) {
    final date = parseStatementDate(at(row, mapping.date), dayFirst: dayFirst);
    final description = at(
      row,
      mapping.description,
    ).replaceAll(RegExp(r'\s+'), ' ');
    double? amount;
    if (mapping.amount != null) {
      amount = parseStatementAmount(at(row, mapping.amount));
      if (amount != null && chargesArePositive) amount = -amount;
    } else {
      final debit = parseStatementAmount(at(row, mapping.debit))?.abs() ?? 0;
      final credit = parseStatementAmount(at(row, mapping.credit))?.abs() ?? 0;
      amount = credit - debit;
    }
    if (date == null || description.isEmpty || amount == null || amount == 0) {
      skipped++;
      continue;
    }
    final key =
        '${date.toIso8601String()}|$amount|${description.toLowerCase()}';
    final seq = seen.update(key, (n) => n + 1, ifAbsent: () => 0);
    rows.add(
      StatementRow(
        postedAt: date,
        description: description,
        amount: (amount * 100).roundToDouble() / 100,
        seq: seq,
      ),
    );
  }
  return ParseResult(rows: rows, skipped: skipped);
}
