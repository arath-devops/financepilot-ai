import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart' show csv;
import 'package:excel/excel.dart';
import 'package:financepilot/core/money/money_format.dart';
import 'package:financepilot/features/dashboard/domain/dashboard.dart';
import 'package:financepilot/features/transactions/domain/transaction.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;

enum ReportFormat {
  pdf('application/pdf'),
  xlsx('application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'),
  csv('text/csv');

  new(this.mimeType);

  final String mimeType;
}

/// Everything a monthly report shows: the dashboard of the month plus its
/// movements.
class ReportData {
  const new({
    required this.householdName,
    required this.month,
    required this.dashboard,
    required this.transactions,
  });

  final String householdName;
  final DateTime month;
  final DashboardData dashboard;
  final List<Transaction> transactions;

  String fileName(ReportFormat format) =>
      'reporte-${dateOnly(month).substring(0, 7)}.${format.name}';
}

/// Builds the report file. Figures come as the server computed them.
Future<Uint8List> buildReport(
  ReportFormat format,
  ReportData data,
  AppLocalizations l,
  String locale,
) async => switch (format) {
  .csv => _csv(data, l),
  .xlsx => _xlsx(data, l),
  .pdf => await _pdf(data, l, locale),
};

List<String> _movementHeader(AppLocalizations l) => [
  l.reportDate,
  l.reportDescription,
  l.reportCategory,
  l.reportAccount,
  l.reportAmount,
  l.reportCurrency,
];

List<Object> _movementRow(Transaction t, AppLocalizations l) => [
  dateOnly(t.postedAt),
  t.description,
  t.categoryName ?? (t.isTransfer ? l.directionTransfer : l.noCategory),
  t.accountName,
  t.signedAmount,
  t.currency.code,
];

/// Text a spreadsheet would run as a formula starts with a quote instead.
Object _safe(Object v) =>
    v is String && v.startsWith(RegExp('[=+@-]')) ? "'$v" : v;

Uint8List _csv(ReportData data, AppLocalizations l) {
  final text = csv.encode([
    _movementHeader(l),
    for (final t in data.transactions) _movementRow(t, l).map(_safe).toList(),
  ]);
  // The BOM makes Excel read the accents as UTF-8.
  return Uint8List.fromList(utf8.encode('﻿$text'));
}

List<(String, double)> _kpis(DashboardKpis k, AppLocalizations l) => [
  (l.kpiIncome, k.income),
  (l.kpiExpense, k.expense),
  (l.kpiSavings, k.savings),
  (l.kpiBalance, k.balance),
  (l.kpiNetWorth, k.netWorth),
  (l.kpiDebts, k.debts),
];

Uint8List _xlsx(ReportData data, AppLocalizations l) {
  final book = Excel.createExcel();
  final defaultSheet = book.getDefaultSheet()!;
  final summary = book[l.reportSummary];
  final moves = book[l.reportMovements];
  book
    ..setDefaultSheet(l.reportSummary)
    ..delete(defaultSheet);
  CellValue cell(Object v) =>
      v is num ? DoubleCellValue(v.toDouble()) : TextCellValue('${_safe(v)}');
  final d = data.dashboard;
  summary
    ..appendRow([TextCellValue(data.householdName)])
    ..appendRow([TextCellValue(dateOnly(data.month).substring(0, 7))])
    ..appendRow([
      TextCellValue(l.reportCurrency),
      TextCellValue(d.currency.code),
    ])
    ..appendRow([]);
  for (final (label, value) in _kpis(d.kpis, l)) {
    summary.appendRow([TextCellValue(label), cell(value)]);
  }
  summary
    ..appendRow([])
    ..appendRow([
      TextCellValue(l.reportCategory),
      TextCellValue(l.reportAmount),
    ]);
  for (final c in d.byCategory) {
    summary.appendRow([
      TextCellValue(c.name.isEmpty ? l.noCategory : c.name),
      cell(c.amount),
    ]);
  }
  moves.appendRow([for (final h in _movementHeader(l)) TextCellValue(h)]);
  for (final t in data.transactions) {
    moves.appendRow([for (final v in _movementRow(t, l)) cell(v)]);
  }
  return Uint8List.fromList(book.encode()!);
}

Future<Uint8List> _pdf(ReportData data, AppLocalizations l, String locale) {
  // shortcut: built-in Helvetica only draws Latin-1 (+ €); bundle a TTF if
  // users need other scripts or emoji in the PDF.
  String text(String s) => s.replaceAll(RegExp('[^\u0000-ÿ€]'), '?');
  final d = data.dashboard;
  String money(num v) => text(formatMoney(v, d.currency, locale: locale));
  final title = DateFormat.yMMMM(locale).format(data.month);
  final doc = pw.Document()
    ..addPage(
      pw.MultiPage(
        build: (_) => [
          pw.Header(level: 0, text: text('${data.householdName} · $title')),
          pw.Header(text: text(l.reportSummary)),
          pw.TableHelper.fromTextArray(
            data: [
              for (final (label, value) in _kpis(d.kpis, l))
                [text(label), money(value)],
            ],
          ),
          pw.Header(text: text(l.reportByCategory)),
          pw.TableHelper.fromTextArray(
            headers: [text(l.reportCategory), text(l.reportAmount), '%'],
            data: [
              for (final c in d.byCategory)
                [
                  text(c.name.isEmpty ? l.noCategory : c.name),
                  money(c.amount),
                  (c.share * 100).toStringAsFixed(1),
                ],
            ],
          ),
          pw.Header(text: text(l.reportMovements)),
          pw.TableHelper.fromTextArray(
            headers: [
              for (final h in _movementHeader(l).take(4)) text(h),
              text(l.reportAmount),
            ],
            data: [
              for (final t in data.transactions)
                [
                  dateOnly(t.postedAt),
                  text(t.description),
                  text(
                    t.categoryName ??
                        (t.isTransfer ? l.directionTransfer : l.noCategory),
                  ),
                  text(t.accountName),
                  text(formatMoney(t.signedAmount, t.currency, locale: locale)),
                ],
            ],
          ),
        ],
      ),
    );
  return doc.save();
}
